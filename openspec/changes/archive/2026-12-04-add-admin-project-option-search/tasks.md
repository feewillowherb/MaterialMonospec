## 1. UrbanManagement Admin

- [x] 1.1 Add the bounded authenticated Urban project-options endpoint and verify search and product scoping.
- [x] 1.2 Switch the shared record-list project filter to on-demand loading, with debouncing, request reuse, and retained URL selections.
- [x] 1.3 Verify all four record routes and confirm both project-management pages retain their catalog and status requests.

## 2. MaterialMonospec

- [x] 2.1 Add and syntax-check the production Admin-only release entry point, including previous-image rollback and checks for changes to other containers.

Admin build and six GovProject service tests passed. Chromium with mocked APIs verified all six routes, URL project selection, on-demand options, stale response handling, and same-session request reuse. Production rollout follows archive and merge.
