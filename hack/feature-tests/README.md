# OpenCloud Desktop feature tests (reference)

These `.feature` files are copied from the OpenCloud Desktop GUI test suite
(`https://github.com/opencloud-eu/desktop`, `test/gui/features/`) as reference
material for CloudFS e2e test generation.

## Included

Only sync-behavior-relevant features were copied. GUI/account/activity/UI-only
features were excluded (`add-account`, `login-logout`, `activity`,
`file-context-menu`, `remove-account-connection`, `tabs-settings`).

| Local file | Origin |
|---|---|
| `delete.feature` | `test/gui/features/delete-files-folders/delete.feature` |
| `edit.feature` | `test/gui/features/edit-files/edit.feature` |
| `moveFilesFolders.feature` | `test/gui/features/move-files-folders/moveFilesFolders.feature` |
| `spaces.feature` | `test/gui/features/spaces/spaces.feature` |
| `sync-edge-cases.feature` | `test/gui/features/sync-edge-cases/syncResources.feature` |
| `sync-resources.feature` | `test/gui/features/sync-resources/syncResources.feature` |
| `vfs.feature` | `test/gui/features/vfs/vfs.feature` |

The two upstream `syncResources.feature` files were renamed to avoid collision.

## Regenerate YAML

From the repository root:

```sh
ruby hack/parse-feature-tests hack/feature-tests hack/feature-tests.yaml
```

This produces `hack/feature-tests.yaml`, a structured document containing
features, backgrounds, scenarios/outlines, steps, tags, doc strings, tables,
and examples for downstream test generation.
