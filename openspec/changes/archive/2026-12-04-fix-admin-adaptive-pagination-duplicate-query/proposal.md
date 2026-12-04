## Why

Admin server-paginated tables request a default page while the table measures its available height. The initial measurement can then request the same page again with a different size.

## What Changes

- Start adaptive server pagination after the first measurable viewport and use the URL page and filters for that request.
- Keep the page capacity stable when server rows arrive. Recalculate on a genuine viewport resize.
- Cover both project routes in regression verification because they share the adaptive table and paginate locally.

## Capabilities

### Modified Capabilities

- `admin-vue-workspace` defines how adaptive and fixed server pagination start and how project pagination affects network requests.

## Impact

UrbanManagement Admin Vue client, shared table, and pagination composable. Existing list endpoints continue to receive the same pagination and filter parameters.
