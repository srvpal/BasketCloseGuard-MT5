# BasketCloseGuard 2.02

15 December 2026 · Source review release

## Change in default behavior

The new **IncludeNewPositions** input defaults to **false**. The qualifying snapshot is now the default limit of closing authority. Only the original tickets with matching identifiers are eligible. The guard still measures all positions when deciding whether to start. Later positions left open prevent OFF and are listed for review. Setting the input to true explicitly restores the three-pass account-wide cleanup behavior, including manual positions. The selection appears in the dashboard, arming message and Live confirmation.

## Changes from v2.01

| Finding | Correction and relevant functions | Offline evidence |
|---|---|---|
| One missing quote could halt the batch | Submit and LocalFailure charge the existing preparation budget. An exhausted local failure records the identity, volume and reason through Quarantine, then permits the next eligible ticket. | APPENDIX no_quote_A, TICKET quote, price, volume and fill-policy cases |
| Four confirmed partials could leave a separate symbol untouched | Reconcile and ProvenResidual require final order evidence and matching remaining lots. An exhausted reconciled residual is quarantined. Eligibility for later original tickets survives. | APPENDIX DONE_PARTIAL and REJECT, changed ticket with same identifier, mixed attempts |
| Uncertainty must never permit a duplicate | Conflicting messages and inconsistent volume evidence remain held. ReviewResponse uses the same residual proof after an interruption. Explicit server or client authorization denials stop the cycle. All quarantines prohibit OFF and retain review markers. | TICKET timeout, active order, missing history, inconsistent fill, conflict, identity and permission cases |
| A pre-opening P/L could be used at 16:15 | Monitor brackets each sample with two UTC readings. SameWindow requires the same IST day, matching window state and nondecreasing time. The trigger requires an open sample. One fresh sample is permitted immediately on crossing into the window. | APPENDIX cross_window and normal_in_band, WINDOW both rules, midnight, date jump and rollback |
| Later tickets could close without an explicit scope choice | Pump prevents cleanup captures by default. ExposureBeforeCommit stops the pending switch attempt when later exposure is detected. ReportExposure lists remaining tickets. | APPENDIX new_position_inside_wait_band, SCOPE and carried-forward opt-in cleanup tests |
| A late fill could leave the completion flag true | CompleteShutdown records the verified UTC and IST timestamps. WatchCompletion replaces completion with a latched dashboard warning and one Experts warning if exposure returns. No automatic rearm, close, or switch change is made. | APPENDIX before_late and after_late, LATE date change, reconnect and rearm cases |
| A later UI change may still defeat OFF | Preserve fresh control checks, bounded deadlines and failure reporting. A missing switch after arming and a persistent menu obstruction remain explicit faults. | APPENDIX missing_switch_after_arm and menu_blocked |

The single EA still starts disarmed with DryRun=true, AllowDemo=false and AllowLive=false. Both exit rules, separate USD Demo and USC or USD Live thresholds, decimal comparison, the 16:15 IST schedule, continuous idle rollover, daily cutoff, manual arming, Windows preflight and dual locks are retained. No external runtime component was added.

See [TEST_REPORT.md](TEST_REPORT.md) for reproduction instructions and limitations. MetaEditor and actual terminal execution remain unverified.
