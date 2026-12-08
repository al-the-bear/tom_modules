// Copyright (c) 2026 Peter Nicolai Alexis Kyaw
// SPDX-License-Identifier: BSD-3-Clause
//
// ZetaOffice's office thread (Module.uno_scripts, after zeta.js): loads the
// document (read-only when asked), reports its modified state and history,
// stores it, runs undo and redo, switches it between read-only and editing.
// Messages to and from the page go through zetajs.mainPort.
'use strict';

let zetajs, css, context, desktop, toolkit, dispatcher;
let xModel = null;
// Whether the shown document carries changes no file has (a document with
// unsaved changes loaded again read-only, where its modified flag is not
// kept).
let carried = false;
let fullScreen = null;

function post(message) { zetajs.mainPort.postMessage(message); }

function kindOf(model) {
  if (model.queryInterface(zetajs.type.interface(css.text.XTextDocument))) return 'text';
  if (model.queryInterface(zetajs.type.interface(css.sheet.XSpreadsheetDocument))) return 'spreadsheet';
  if (model.queryInterface(zetajs.type.interface(css.drawing.XDrawPagesSupplier))) return 'presentation';
  return 'other';
}

function product() {
  try {
    const provider = css.configuration.theDefaultProvider(context);
    const access = provider.createInstanceWithArguments(
      'com.sun.star.configuration.ConfigurationAccess',
      [new css.beans.PropertyValue({ Name: 'nodepath', Value: '/org.openoffice.Setup/Product' })]);
    return zetajs.fromAny(access.getByName('ooName')) + ' ' +
      zetajs.fromAny(access.getByName('ooSetupVersionAboutBox'));
  } catch (e) {
    return '';
  }
}

function history() {
  try {
    const undo = xModel.getUndoManager();
    post({ type: 'history', canUndo: undo.isUndoPossible(), canRedo: undo.isRedoPossible() });
  } catch (e) { /* no undo manager */ }
}

function modified() {
  try { post({ type: 'modified', value: xModel.isModified() }); } catch (e) { /* gone */ }
  history();
}

function frame() { return xModel.getCurrentController().getFrame(); }

function unoMessage(e) {
  let message = String(e);
  try { message = String(zetajs.getAnyType(zetajs.catchUnoException(e))); } catch (x) { /* plain JS error */ }
  return message;
}

function property(name, value) {
  return new css.beans.PropertyValue({ Name: name, Value: value });
}

// A read-only document: LibreOffice refuses every edit and greys out its
// editing commands; LockEditDoc takes away "Edit Document", with which the
// user would switch it to editing.
function loadArguments(readOnly) {
  return readOnly ? [property('ReadOnly', true), property('LockEditDoc', true)] : [];
}

// The document at [url]; throws with the reason when LibreOffice cannot read
// it.
function open(url, readOnly) {
  // '_default' reuses the start frame for the first document; every later
  // url is a new one (a held copy), so it opens in a frame of its own.
  const model = desktop.loadComponentFromURL(url, '_default', 0, loadArguments(readOnly));
  if (!model) {
    throw new Error('LibreOffice found no document in it (the file is damaged or not in a format it reads)');
  }
  return model;
}

// Commands a read-only document never takes: macros reach the document
// through the API, which LibreOffice's read-only mode does not stop, and
// LibreOffice's own save of a read-only document is Save As into the
// page's memory.
const refusedWhileReadOnly = new Set([
  '.uno:RunMacro', '.uno:MacroDialog', '.uno:MacroOrganizer',
  '.uno:ScriptOrganizer', '.uno:BasicIDEAppear', '.uno:EditDoc',
  '.uno:Save', '.uno:SaveAs', '.uno:SaveAll',
]);

function refused(command) {
  return refusedWhileReadOnly.has(command) ||
    command.startsWith('macro:') || command.startsWith('vnd.sun.star.script:');
}

// SearchItem.Command: REPLACE (2) and REPLACE_ALL (3) change the document.
function replaces(args) {
  for (const p of args || []) {
    if (p.Name !== 'SearchItem.Command') continue;
    let value = p.Value;
    try { value = zetajs.fromAny(value); } catch (e) { /* plain already */ }
    return value === 2 || value === 3;
  }
  return false;
}

// Find without replace: a search dispatch that refuses replacing.
function findOnly(next) {
  return zetajs.unoObject([css.frame.XDispatch], {
    dispatch(url, args) {
      if (replaces(args)) {
        post({ type: 'trail', text: 'read-only: replace refused' });
        return;
      }
      next.dispatch(url, args);
    },
    addStatusListener(listener, url) { next.addStatusListener(listener, url); },
    removeStatusListener(listener, url) { next.removeStatusListener(listener, url); },
  });
}

// A read-only document still takes Replace and Replace All (Find &
// Replace, `.uno:ExecuteSearch`) and macros: the frame's interceptor
// refuses them, and the menus grey out what it answers no dispatch for.
function guard(model) {
  const target = model.getCurrentController().getFrame();
  let master = null;
  let slave = null;
  const interceptor = zetajs.unoObject([css.frame.XDispatchProviderInterceptor], {
    getSlaveDispatchProvider() { return slave; },
    setSlaveDispatchProvider(provider) { slave = provider; },
    getMasterDispatchProvider() { return master; },
    setMasterDispatchProvider(provider) { master = provider; },
    queryDispatch(url, name, flags) {
      const command = url.Complete;
      if (refused(command)) return null;
      const next = slave ? slave.queryDispatch(url, name, flags) : null;
      if (next && command === '.uno:ExecuteSearch') return findOnly(next);
      return next;
    },
    queryDispatches(requests) {
      return requests.map((r) => interceptor.queryDispatch(r.FeatureURL, r.FrameName, r.SearchFlags));
    },
  });
  target.registerDispatchProviderInterceptor(interceptor);
}

function isReadOnly(model) {
  try { return !!model.isReadonly(); } catch (e) { return false; }
}

// Shows [model]: listens to its changes, reports it loaded.
function show(model, unsaved) {
  xModel = model;
  carried = unsaved;
  if (isReadOnly(model)) {
    try { guard(model); } catch (e) { post({ type: 'trail', text: 'guard: ' + unoMessage(e) }); }
  }
  if (unsaved) {
    // Writable: the flag is set again. Read-only: LibreOffice may refuse it;
    // `unsaved` in the message tells the controller.
    try { xModel.setModified(true); } catch (e) { /* read-only */ }
  }
  xModel.addModifyListener(zetajs.unoObject([css.util.XModifyListener], {
    modified() { if (model === xModel) modified(); },
    disposing() {},
  }));
  // The document's window fills the canvas.
  if (!fullScreen) {
    fullScreen = setInterval(() => { try { toolkit.getActiveTopWindow().FullScreen = true; } catch (e) { /* none */ } }, 1000);
  }
  post({
    type: 'loaded', kind: kindOf(xModel), product: product(),
    readOnly: isReadOnly(xModel), unsaved,
  });
  modified();
}

function load(url, readOnly) {
  // A file LibreOffice cannot read yields no model (or an exception): the
  // load fails with the reason, before anything touches the model.
  let model;
  try {
    model = open(url, readOnly);
  } catch (e) {
    post({ type: 'error', code: 'loadFailed', message: unoMessage(e) });
    return;
  }
  show(model, false);
}

// Loads the shown document again read-only, or for editing, from a copy at
// [url] (a new path in the page's memory, never the file): a document with
// unsaved changes is stored there in its own format ([filter]) so they stay,
// one without is copied. Undo history does not survive a load.
function setReadOnly(readOnly, url, filter) {
  if (!xModel) return;
  const old = xModel;
  let unsaved = carried;
  try { unsaved = unsaved || old.isModified(); } catch (e) { /* gone */ }
  if (unsaved) {
    old.storeToURL(url, filter ? [property('FilterName', filter)] : []);
  } else {
    css.ucb.SimpleFileAccess.create(context).copy(zetajs.fromAny(old.getURL()), url);
  }
  let model;
  try {
    model = open(url, readOnly);
  } catch (e) {
    post({ type: 'error', code: 'setReadOnlyFailed', message: unoMessage(e) });
    return;
  }
  // The changes are in the copy now: the old document closes without asking.
  try { old.setModified(false); } catch (e) { /* read-only */ }
  try { old.close(true); } catch (e) { post({ type: 'trail', text: 'close: ' + unoMessage(e) }); }
  show(model, unsaved);
}

function store(copy, url, filter) {
  try {
    if (copy) {
      // A copy: the flag stays set, as UNO defines storeToURL.
      xModel.storeToURL(url, [new css.beans.PropertyValue({ Name: 'FilterName', Value: filter })]);
      post({ type: 'stored', ok: true, copy: true, path: url.replace('file://', '') });
    } else {
      // In place, in its own format: clears the modified flag.
      xModel.store();
      post({ type: 'stored', ok: true, copy: false, path: zetajs.fromAny(xModel.getURL()).replace('file://', '') });
      modified();
    }
  } catch (e) {
    post({ type: 'stored', ok: false, copy, error: unoMessage(e) });
  }
}

function dispatch(command) {
  dispatcher.executeDispatch(frame(), command, '', 0, []);
  modified();
}

// Test hooks: an edit through UNO at the start of the document, and its text.
function target(kind) {
  if (kind === 'text') return xModel.getText();
  if (kind === 'spreadsheet') return xModel.getSheets().getByIndex(0).getCellByPosition(0, 0);
  if (kind === 'presentation') return xModel.getDrawPages().getByIndex(0).getByIndex(0);
  return null;
}

function edit(text) {
  const kind = kindOf(xModel);
  const t = target(kind);
  if (kind === 'text') {
    // At the view cursor, where Writer puts it after loading: past hidden
    // and protected sections. The body's own start may lie in one (a letter
    // template's hidden protected section), where an insert is refused.
    let into = t, at = t.getStart();
    try {
      const cursor = xModel.getCurrentController().getViewCursor();
      into = cursor.getText();
      at = cursor.getStart();
    } catch (e) { /* no view cursor: the body's start */ }
    into.insertString(at, text, false);
  } else {
    t.setString(text + t.getString());
  }
  // Impress raises no modify event for a shape's text set through UNO
  // (Writer and Calc do): the change is real, so the flag is set here.
  if (!xModel.isModified()) xModel.setModified(true);
  modified();
}

function read() {
  const t = target(kindOf(xModel));
  post({ type: 'text', text: t ? t.getString() : '' });
}

// Test hook: tries what a user of a read-only document could, through the
// dispatcher as the menus do ("Edit Document", typing, deleting, Replace
// All), and reports what the document is then.
function probeReadOnly() {
  const kind = kindOf(xModel);
  const before = target(kind) ? target(kind).getString() : '';
  const results = {};
  const tries = [
    ['.uno:EditDoc', []],
    ['.uno:InsertText', [property('Text', 'ZETAPROBE')]],
    ['.uno:SelectAll', []],
    ['.uno:Delete', []],
    ['.uno:ExecuteSearch', [
      property('SearchItem.SearchString', 'e'),
      property('SearchItem.ReplaceString', 'ZETAPROBE'),
      property('SearchItem.Command', 3),
    ]],
  ];
  for (const [command, args] of tries) {
    const was = target(kind) ? target(kind).getString() : '';
    try {
      dispatcher.executeDispatch(frame(), command, '', 0, args);
      const now = target(kind) ? target(kind).getString() : '';
      results[command] = now === was ? 'no change' : 'changed';
    } catch (e) {
      results[command] = unoMessage(e);
    }
  }
  // Macros and LibreOffice's own save answer no dispatch (the menus grey
  // them out); copying and finding do.
  for (const command of ['.uno:RunMacro', '.uno:Save', '.uno:SaveAs', '.uno:Copy', '.uno:SearchDialog']) {
    try {
      const url = { val: new css.util.URL({ Complete: command }) };
      css.util.URLTransformer.create(context).parseStrict(url);
      results[command] = frame().queryDispatch(url.val, '', 0) ? 'offered' : 'refused';
    } catch (e) {
      results[command] = unoMessage(e);
    }
  }
  const t = target(kind);
  post({
    type: 'probe', readOnly: isReadOnly(xModel), modified: xModel.isModified(),
    unchanged: (t ? t.getString() : '') === before, results,
  });
}

Module.zetajs.then(function (pZetajs) {
  zetajs = pZetajs;
  css = zetajs.uno.com.sun.star;
  context = zetajs.getUnoComponentContext();
  desktop = css.frame.Desktop.create(context);
  toolkit = css.awt.Toolkit.create(context);
  dispatcher = css.frame.DispatchHelper.create(context);
  zetajs.mainPort.onmessage = function (event) {
    const m = event.data;
    try {
      switch (m.cmd) {
        case 'load': load(m.url, !!m.readOnly); break;
        case 'setReadOnly': setReadOnly(!!m.readOnly, m.url, m.filter); break;
        case 'probeReadOnly': probeReadOnly(); break;
        case 'save': store(false); break;
        case 'saveCopy': store(true, m.url, m.filter); break;
        case 'undo': dispatch('.uno:Undo'); break;
        case 'redo': dispatch('.uno:Redo'); break;
        case 'edit': edit(m.text); break;
        case 'read': read(); break;
      }
    } catch (e) {
      post({ type: 'error', code: m.cmd + 'Failed', message: String(e) });
    }
  };
  post({ type: 'ready' });
});
