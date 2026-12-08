# tom_office_host — guidelines

The development notes of the LibreOfficeKit helper. The workspace's own
guidelines apply first; these add what is particular to this package.

| Document | Purpose |
| --- | --- |
| [build.md](build.md) | Building the helper (`dart build cli`), running it from source, regenerating the FFIgen bindings, taking in new LibreOfficeKit headers, the tests that need LibreOffice, and what `setViewReadOnly` covers in LibreOffice 26.8.3.1 |

The design is the tom_forge quest's working document
`_ai/quests/tom_forge/ideas/office_and_pdf_integration_prototype/office_and_pdf_integration_prototype.docspecs.md`,
section `part-lok-helper`; the first spike's findings are in
`spikes/lok_spike.md` beside it.
