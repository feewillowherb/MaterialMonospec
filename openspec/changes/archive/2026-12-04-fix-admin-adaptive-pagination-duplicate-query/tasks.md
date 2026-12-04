## 1. UrbanManagement

- [x] 1.1 Gate the initial server list load on the measured capacity and keep the capacity stable when data arrives.
- [x] 1.2 Verify adaptive and fixed modes for all four server-paginated pages and local pagination for both project routes.

Chromium regression with mocked APIs covered all six routes. The four server lists each sent one initial request, one for a viewport capacity change, and one in fixed-size mode across resizing. Switching from checkpoint to finished-product sent one request for the new source. Both project routes kept the initial project and status-summary requests at one each across resize, fixed-size selection, and page navigation. Vite production build passed.
