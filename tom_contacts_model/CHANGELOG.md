# Changelog

## 0.1.0

### Added

- **The record.** `Contact`: the vCard 4.0 properties `UID`, `KIND`, `FN`,
  `N`, `NICKNAME`, `PHOTO`, `BDAY`, `ADR`, `TEL`, `EMAIL`, `ORG`, `TITLE`,
  `ROLE`, `URL`, `NOTE`, `CATEGORIES` and `REV`, each with its parameters —
  `TYPE`, `PREF` and `LABEL` on a repeated property (`ContactEntry`), the
  others kept verbatim, a vCard group under `contactGroupKey` — and every
  other property kept in order (`ContactProperty`).
- **`.vcf`.** `VCardCodec`: reads vCard 4.0 and 3.0 (line folding, escaping,
  quoted and RFC 6868 parameter values, `type=pref`, inline `PHOTO` as a
  `data:` URI), mints a `urn:uuid:` id for a card without a `UID`, reports
  what it could not read (`VCardProblem`); writes vCard 4.0 (folding at 75
  octets, `CRLF`), a whole list or one group.
- **Import.** `ContactsImportPlan`: the cards matched by `UID` — added,
  updated, unchanged — and the list after applying it.
- **Merge.** `mergeContacts`: three-way, per record by `UID`, the later
  `REV` taking a record both sides changed, the conflicts listed.
- **Map form.** `ContactsSectionCodec`: the list as `{contacts: [...]}` with
  a fixed key order, for a document to store.
