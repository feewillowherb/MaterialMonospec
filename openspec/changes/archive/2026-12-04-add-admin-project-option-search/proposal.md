## Why

The weighing, approval, checkpoint, and finished-product pages load up to 1000 project records on entry for a filter that the operator may never open. The project-management query computes live device status and returns fields that the filter does not consume.

## What Changes

- Fetch project choices when the project filter opens and search by project name, access code, or contractor.
- Return a small set of project options from an authenticated query scoped to the Urban project catalog.
- Reuse and coalesce recent searches within the current Admin session while keeping the selected project name visible and preserving existing URL filters.

## Capabilities

### Modified Capabilities

- `admin-vue-workspace` defines on-demand project filter options for weighing, approval, and passage lists.

## Impact

UrbanManagement Admin Vue and the Admin project query API. Project management keeps its own catalog and live-status queries.
