## Design

The Admin query loads the canonical product catalog and takes one live connection snapshot. It reuses the device aggregator, resolves status by source project ID with the stored ID as fallback, and keeps projects without status. Urban includes its legacy and V2 project records and suppresses replaced V1 rows. Recycle uses its own product scope. Build the management row contract with the fields the table and its operations consume.

Sort by product-scoped IPC status with creation time and project ID as tie-breakers. Calculate toolbar counts over the product catalog before page filters. Apply the status, abnormal, completed, and committed keyword filters before slicing. The page size is bounded to 100. The two views share server pagination and the existing initial measurement gate. Project rows use a stable estimated height for capacity, and long content stays accessible via table scrolling.
