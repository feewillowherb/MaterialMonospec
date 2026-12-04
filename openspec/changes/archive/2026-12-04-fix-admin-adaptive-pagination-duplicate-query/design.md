## Design

The shared pagination composable queues a list load in adaptive mode until the first valid viewport measurement. The first measurement releases the queued load even when its capacity equals the default. Following measurements reload only when capacity changes and keep the previous page's first record in view. Fixed sizes load immediately. Filter option requests can run in parallel with the initial list load.

Server-paginated tables calculate capacity using the existing 64 px row-height estimate before and after loading. Long or irregular rows remain accessible through the table's internal scroll area. Project tables continue to measure rendered row heights and use local slicing.

Keep the URL page for the first measurement. When switching between checkpoint and finished-product routes, reuse a completed measurement for the same table and mode. Selecting adaptive mode after a fixed mode waits for a fresh measurement.
