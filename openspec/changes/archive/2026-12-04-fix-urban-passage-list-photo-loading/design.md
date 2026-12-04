## Design

Keep source-specific filters, pagination, contractor lookup, and the existing page-level attachment lookup. Map the selected photo metadata into the existing `PreviewPhotoItemDto` contract. Remove the per-row file-service call and the obsolete Base64 properties from `UrbanPassageListItemDto`. Keep the existing chronological choice of passage photos. The Admin photo column already uses the authenticated attachment URL, including its lightbox and empty slots. Government sync still reads originals through `IFileService` for its outbound payloads.

The removed response properties were used by the retired passage photo dialog. The current Admin frontend and the repository's passage reconciliation consumer do not read them.
