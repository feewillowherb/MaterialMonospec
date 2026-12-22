# Design: Fix Vzvision LPR Callback Image Capture

## Context

`VzvisionLprService` integrates with `VzLPRSDK.dll` via P/Invoke (`VzvisionSdk.cs`). Currently:
1. `TryOpenDeviceLocked` calls `VzLPRClient_SetPlateInfoCallBack(h, cb, IntPtr.Zero, 0)`, disabling callback image delivery.
2. `TrySaveVzLprAttachment` assumes `VZ_LPRC_IMAGE_INFO.pBuffer` contains JPEG data, allocates `uWidth * uHeight * 3`, copies unmanaged memory directly, scans backwards for `0xFF 0xD9`, and passes the bytes to `JpegCompressionUtil.TryCompressJpegBytes`.

Verification against the bundled `win-x64` `VzLPRSDK.dll` confirms that `VzLPRClient_ImageEncodeToJpeg` is exported with `StdCall` signature:

```csharp
[DllImport(DllName, CallingConvention = CallingConvention.StdCall)]
public static extern int VzLPRClient_ImageEncodeToJpeg(
    IntPtr pImgInfo,
    [Out] byte[] pDstBuf,
    int uSizeBuf,
    int nQuality);
```

Observed behavior against real `VzLPRSDK.dll`:
- Valid `VZ_LPRC_IMAGE_INFO` (raw pixel buffer) returns positive written JPEG byte count (`> 0` and `<= uSizeBuf`), starting with `0xFF 0xD8` and ending with `0xFF 0xD9`; `nQuality` controls compression size.
- Insufficient output buffer returns negative code (`-2`).
- Invalid image dimensions or null `pBuffer` returns negative code (`-1`).

## Key Decisions

1. **Use `VzLPRClient_ImageEncodeToJpeg` instead of `VzLPRClient_ImageSaveToJpeg`**
   - `VzLPRClient_ImageSaveToJpeg` accepts an ANSI path (`LPStr`), which risks encoding failures when filenames contain Chinese license plates (e.g., `浙A35069D_...jpg`).
   - Encoding to a managed `byte[]` buffer inside the callback and writing with `File.WriteAllBytes` guarantees UTF-16 Windows path safety and avoids relying on `pImgFull` after the SDK callback returns.
2. **Pass `JpegCompressionUtil.LprCompressionQuality` directly to SDK encoder**
   - Avoids redundant GDI+ decode + re-encode on the unmanaged SDK callback thread, reducing callback latency and memory churn while honoring the single source of truth for LPR JPEG quality (`90`).
3. **5 MB JPEG output buffer ceiling**
   - Aligns with `CaptureSnapshotBytes` (`VzLPRClient_GetSnapImageToBuf`), removes the buggy raw `uWidth * uHeight * 3 <= 10MB` guard that would drop >=4MP cameras, and validates `written > 0 && written <= buffer.Length`.
4. **Structured warning diagnostics**
   - Log warnings with device/plate/code context when `pImgFull == IntPtr.Zero`, `imgInfo.pBuffer == IntPtr.Zero`, or `VzLPRClient_ImageEncodeToJpeg` returns `<= 0`, instead of returning `null` silently.
5. **Testability without physical camera**
   - Keep `TrySaveVzLprAttachment` accessible (`internal`) or factor an `internal` helper using `VzvisionSdk.VzLPRClient_ImageEncodeToJpeg` so unit tests can invoke the real `VzLPRSDK.dll` with an unmanaged `VZ_LPRC_IMAGE_INFO` struct and verify valid JPEG output on disk as well as null/error edge cases.

## Risks & Trade-offs

- **Callback bandwidth/CPU when `bEnableImage = 1`**: The camera sends frame image data alongside recognition results. Encoding directly to JPEG via SDK with `LprCompressionQuality` (without GDI+ re-encoding) keeps per-callback work minimal.
- **Native pointer lifetime**: `pImgFull` is only valid during `OnPlateInfo`. All unmanaged access (`Marshal.PtrToStructure` + `VzLPRClient_ImageEncodeToJpeg`) completes synchronously before `OnPlateInfo` returns.
