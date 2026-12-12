// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause
//
// The main thread of TomZetaOfficeView's page. The query names where
// ZetaOffice's files are (`zeta`: the desktop's cache, or in a browser
// allotropia's CDN), the document (`doc`, `name`), where the saved bytes go
// (`save`, `copy`: a URL they are POSTed to, or `blob`, a blob URL handed
// back in the `saved` message) and whether it opens read-only
// (`readOnly=1`). Everything the page says goes to Dart through the `forge`
// JavaScript handler; Dart calls `window.forgeBridge`. ZetaOffice ending in
// use (WebAssembly aborted, memory ran out, an uncaught error) is reported
// as an `error` with the code `aborted`, `outOfMemory` or `crashed`.
'use strict';
(function () {
  const params = new URLSearchParams(location.search);
  const abs = (p) => new URL(p, location.href).href;
  const zetaBase = abs(params.get('zeta') || '../zeta/');
  const docUrl = params.get('doc');
  const name = params.get('name') || 'document';
  const saveUrl = params.get('save');
  const copyUrl = params.get('copy');
  const readOnly = params.get('readOnly') === '1';
  const dir = '/tmp/office';
  // The copies a switch between read-only and editing loads, each in a
  // folder of its own so the file keeps its name.
  let held = 0;
  const docPath = dir + '/' + name;

  // In a browser the webview installs its bridge only when this frame has
  // loaded (a desktop webview does it before the page runs): what the page
  // says before that waits in a queue.
  const queue = [];
  let bridged = false;
  function deliver(message) {
    try {
      window.flutter_inappwebview.callHandler('forge', message);
    } catch (e) {
      console.log('forge ' + JSON.stringify(message));
    }
  }
  function post(message) {
    if (!bridged && window.flutter_inappwebview && window.flutter_inappwebview.callHandler) {
      bridged = true;
    }
    if (bridged) {
      deliver(message);
    } else {
      queue.push(message);
    }
  }
  window.addEventListener('flutterInAppWebViewPlatformReady', () => {
    bridged = true;
    while (queue.length) deliver(queue.shift());
  });
  function trail(text) { post({ type: 'trail', text: String(text) }); }

  // ZetaOffice runs threads on SharedArrayBuffer: only a cross-origin
  // isolated page has it.
  if (!window.crossOriginIsolated) {
    post({
      type: 'error', code: 'notIsolated',
      message: 'The page is not cross-origin isolated (crossOriginIsolated is false).',
    });
    return;
  }

  let port = null;
  const fs = () => window.FS || window.Module.FS;

  // ZetaOffice ending: reported once; the tab says so and offers the file.
  let ended = false;
  // Only what ends ZetaOffice counts: a WebAssembly runtime error or a
  // failed allocation. Any other uncaught error goes to the trail.
  function crashed(what) {
    if (ended) return;
    const text = String(what && what.message ? what.message : what);
    const memory = /out of memory|allocation failed|Array buffer allocation|memory access out of bounds/i.test(text);
    const wasm = (typeof WebAssembly !== 'undefined' && what instanceof WebAssembly.RuntimeError)
      || /^RuntimeError|unreachable|Aborted\(/.test(text);
    if (!memory && !wasm) {
      trail('uncaught: ' + text.slice(0, 300));
      return;
    }
    ended = true;
    post({ type: 'error', code: memory ? 'outOfMemory' : 'crashed', message: text.slice(0, 500) });
  }
  window.addEventListener('error', (event) => crashed(event.error || event.message));
  window.addEventListener('unhandledrejection', (event) => crashed(event.reason));

  window.Module = {
    canvas: document.getElementById('qtcanvas'),
    // Absolute: they are loaded by a worker whose script is a blob.
    uno_scripts: [abs('zeta.js'), abs('office_thread.js')],
    locateFile: (path, prefix) => (prefix || zetaBase) + path,
    // soffice.js is not beside this page: its worker loads it from the cache.
    mainScriptUrlOrBlob: new Blob(
      ["importScripts('" + zetaBase + "soffice.js');"], { type: 'text/javascript' }),
    setStatus: (text) => { if (text) post({ type: 'status', text: String(text) }); },
    onAbort: (what) => {
      if (ended) return;
      ended = true;
      const text = String(what);
      post({
        type: 'error',
        code: /memory/i.test(text) ? 'outOfMemory' : 'aborted',
        message: text.slice(0, 500),
      });
    },
    printErr: (text) => { if (/error|exception/i.test(text)) trail('stderr: ' + text); },
  };
  // Qt follows the canvas's size on resize events.
  setInterval(() => window.dispatchEvent(new Event('resize')), 1000);

  function send(message) {
    if (port) {
      port.postMessage(message);
    } else {
      post({ type: 'error', code: 'notReady', message: 'ZetaOffice is not ready' });
    }
  }

  const filters = {
    docx: 'MS Word 2007 XML', xlsx: 'Calc MS Excel 2007 XML',
    pptx: 'Impress MS PowerPoint 2007 XML', odt: 'writer8', ods: 'calc8',
    odp: 'impress8', doc: 'MS Word 97', xls: 'MS Excel 97',
    ppt: 'MS PowerPoint 97', rtf: 'Rich Text Format', csv: 'Text - txt - csv (StarCalc)',
  };
  const pdfFilters = {
    docx: 'writer_pdf_Export', odt: 'writer_pdf_Export', doc: 'writer_pdf_Export', rtf: 'writer_pdf_Export',
    xlsx: 'calc_pdf_Export', ods: 'calc_pdf_Export', xls: 'calc_pdf_Export', csv: 'calc_pdf_Export',
    pptx: 'impress_pdf_Export', odp: 'impress_pdf_Export', ppt: 'impress_pdf_Export',
  };
  const ext = name.includes('.') ? name.split('.').pop().toLowerCase() : '';

  window.forgeBridge = {
    save() { send({ cmd: 'save' }); },
    saveCopy() {
      send({ cmd: 'saveCopy', url: 'file://' + dir + '/copy/' + name, filter: filters[ext] || '' });
    },
    undo() { send({ cmd: 'undo' }); },
    redo() { send({ cmd: 'redo' }); },
    // The document loaded again read-only (true) or for editing (false),
    // its unsaved changes kept.
    setReadOnly(value) {
      held += 1;
      const folder = dir + '/held/' + held;
      try { fs().mkdirTree(folder); } catch (e) { /* there already */ }
      send({ cmd: 'setReadOnly', readOnly: !!value, url: 'file://' + folder + '/' + name, filter: filters[ext] || '' });
    },
    // Test hooks: an edit through UNO, the text read back, and what a
    // read-only document refuses.
    edit(text) { send({ cmd: 'edit', text: String(text) }); },
    read() { send({ cmd: 'read' }); },
    probeReadOnly() { send({ cmd: 'probeReadOnly' }); },
    // Test hook: runs [source] in the page (the evaluation's measuring
    // scripts post their results through the forge handler themselves).
    run(source) { (0, eval)(String(source)); },
    // Test hook: a PDF copy in the document kind's PDF filter (the
    // evaluation compares ZetaOffice's rendering through it).
    exportPdf() {
      send({ cmd: 'saveCopy', url: 'file://' + dir + '/copy/export.pdf', filter: pdfFilters[ext] || 'writer_pdf_Export' });
    },
  };

  // The saved bytes: POSTed to [url], or with `blob` (a browser, where
  // nothing takes a POST) a blob URL of them, which Dart fetches and
  // revokes. Answers the message's fields.
  async function sendBytes(url, path) {
    const bytes = fs().readFile(path);
    if (url === 'blob') {
      return { bytes: bytes.length, blob: URL.createObjectURL(new Blob([bytes])) };
    }
    const response = await fetch(url, { method: 'POST', body: bytes });
    if (!response.ok) throw new Error('POST answered ' + response.status);
    return { bytes: bytes.length };
  }

  const script = document.createElement('script');
  script.src = zetaBase + 'soffice.js';
  // Module.uno_main exists only once soffice.js has loaded.
  script.addEventListener('load', () => {
    post({ type: 'status', text: 'soffice.js loaded' });
    window.Module.uno_main.then(async (p) => {
      port = p;
      port.onmessage = async (event) => {
        const m = event.data;
        if (m.type === 'stored') {
          if (!m.ok) {
            post({ type: 'saved', ok: false, copy: !!m.copy, error: m.error });
            return;
          }
          try {
            const sent = await sendBytes(m.copy ? copyUrl : saveUrl, m.path);
            post(Object.assign({ type: 'saved', ok: true, copy: !!m.copy }, sent));
          } catch (e) {
            post({ type: 'saved', ok: false, copy: !!m.copy, error: String(e) });
          }
          return;
        }
        post(m);
      };
      try {
        const response = await fetch(docUrl);
        if (!response.ok) throw new Error('the document answered ' + response.status);
        const bytes = new Uint8Array(await response.arrayBuffer());
        try { fs().mkdirTree(dir + '/copy'); } catch (e) { /* there already */ }
        fs().writeFile(docPath, bytes);
        port.postMessage({ cmd: 'load', url: 'file://' + docPath, name, readOnly });
      } catch (e) {
        post({ type: 'error', code: 'loadFailed', message: String(e) });
      }
    });
  });
  script.addEventListener('error', () => post({
    type: 'error', code: 'scriptFailed', message: 'soffice.js did not load',
  }));
  document.body.appendChild(script);
  post({ type: 'status', text: 'starting ZetaOffice' });
})();
