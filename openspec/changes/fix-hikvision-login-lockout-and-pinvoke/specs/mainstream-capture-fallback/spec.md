## MODIFIED Requirements

### Requirement: Automatic fallback to device-side JPEG on mainstream capture failure

When `CaptureJpegFromStreamBatchAsync` is called with `StreamType.Mainstream` and the mainstream capture (`CaptureJpegFromStream`) fails for a request, the system SHALL automatically attempt device-side JPEG capture (`CaptureJpeg`) using the same device config, channel, save path, and `jpegQuality` parameter, **UNLESS** the mainstream capture failed due to a login authentication or account lockout error (`HikvisionErrorDescriptions.IsAuthOrLockoutError`, i.e., HCNetSDK error codes `1`, `13`, `18`, or `153`). On auth/lockout failures, the system MUST skip fallback capture to avoid amplifying failed login attempts and triggering device lockout.

#### Scenario: Mainstream capture fails with stream/decoder error, fallback succeeds
- **WHEN** mainstream capture returns `Success=false` with a non-auth/non-lockout error
- **THEN** the system SHALL call `CaptureJpeg` with the same `config`, `channel`, `saveFullPath`, and `jpegQuality`
- **AND** if `CaptureJpeg` succeeds, the result SHALL have `Success=true` and `FallbackUsed=true`

#### Scenario: Mainstream capture fails with stream/decoder error, fallback also fails
- **WHEN** mainstream capture returns `Success=false` with a non-auth/non-lockout error and the fallback `CaptureJpeg` also fails
- **THEN** the result SHALL have `Success=false` with error messages from both attempts
- **AND** `FallbackUsed` SHALL be `false`

#### Scenario: Mainstream capture fails with auth or lockout error, fallback skipped
- **WHEN** mainstream capture returns `Success=false` with `HcNetSdkError` in `{1, 13, 18, 153}`
- **THEN** the system SHALL NOT invoke `CaptureJpeg` fallback
- **AND** `FallbackUsed` SHALL be `false`
- **AND** the system SHALL log a warning indicating fallback was skipped due to auth/lockout error

#### Scenario: Mainstream capture succeeds
- **WHEN** mainstream capture returns `Success=true`
- **THEN** no fallback SHALL be attempted
- **AND** the result SHALL have `FallbackUsed=false`
