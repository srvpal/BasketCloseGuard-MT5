# BasketCloseGuard 2.02

**Offline source review release. Keep Live disabled.** The package contains one Expert Advisor source file. Compile it once in MetaEditor. Only BasketCloseGuard.ex5 is needed at runtime. There is no companion process, second EA, custom DLL, PowerShell, scheduler or network setup. The EA uses Windows system libraries and creates its own local and shared lock and review files. All scripts in `development` are optional offline tests. Compilation, actual Demo exits and unattended Algo Trading shutdown are unverified.

**The default exit scope has changed.** The trigger measures every open position on the authorized account. With `IncludeNewPositions=false`, only the tickets and identifiers in the qualifying snapshot are eligible for closure. **IncludeNewPositions=true** restores v2.01's broader cleanup and can close later manual or TWS entries on any symbol, regardless of their P/L. The input applies to both profiles. Check it on the dashboard and in the arming log.

The guard does not edit TWS Trend Killer, its chart, settings or pending orders. Global Algo Trading OFF stops automated trading by every EA in this terminal. It cannot prevent manual trading, server-side pending orders or trades from another terminal.

## Install and compile

1. For testing, use a dedicated English-language, 64-bit Windows desktop MT5 terminal connected to an authorized non-FIFO hedging USD Demo. Leave any Live terminal untouched. If upgrading, disarm and remove only the previous guard from its own chart when idle. Resolve unfinished activity first. Stop using any earlier version's companion software. Back up the previous MQ5 and EX5 outside the Experts folder.
2. In that terminal, choose **File → Open Data Folder**. Copy only **BasketCloseGuard.mq5** to **MQL5 → Experts**. No other files from the package belong in MT5.
3. Press **F4** for MetaEditor, open that exact source, check version 2.02, then **F7** to compile. Check Errors and Warnings. Use only a fresh successful build. Verify the timestamp of BasketCloseGuard.ex5 next to the source. Return to MT5, right-click **Expert Advisors** in Navigator and select **Refresh**.
4. Open a **separate, docked chart** for the guard. Never drag it onto the TWS chart. Attach BasketCloseGuard once. Review the source before enabling the EA's **Allow DLL imports** permission in its properties. Leave the terminal-wide DLL default unchanged. Check the **Dependencies** tab for this EA's permission. The only imports are the Windows system libraries user32.dll and kernel32.dll. Do not download replacement DLLs. Respect local security policy.
5. Set Inputs using the table below. Start with **DryRun=true**. Reset old presets before entering the new settings. Click OK. Check that the guard is disarmed. On initialization, a missing account identity, duplicate instance or lock failure can prevent attachment. Resolve the cause first. Open Toolbox → Experts with **Ctrl+T**.
6. Arming requires a connection, global Algo Trading already ON, permission for this EA to trade and the account's trading and expert permissions. This applies to the dry-run decision path too. Use an isolated Demo environment where these conditions are authorized. The guard cannot enable the switch. If access is denied, check the Experts and Journal logs.

[MetaQuotes describes the terminal-wide DLL option as a default](https://www.mql5.com/en/book/common/environment/env_permissions). The guard checks **MQL_DLLS_ALLOWED** for this program. MetaTrader uses [early binding for DLL imports](https://www.mql5.com/en/docs/runtime/imports). A denied or missing import may stop the program before the dashboard can appear, including in dry-run. If the EA loads with access denied, execution arming is refused. Dry-run sends no trade and performs no Windows control action.

## Inputs

| Input | Default | How to use it |
|---|---|---|
| DryRun | true | Preview the decision. False permits actual exits and global shutdown after manual arming. |
| ExitRule | AT_OR_ABOVE_THRESHOLD | Select the required comparison below. |
| ContinuousDailyMonitoring | true | Carry a valid idle arm into the next IST day. False expires it at midnight. |
| IncludeNewPositions | false | Keep false for snapshot-only exits. Set true only to authorize up to three extra account-wide passes, including unrelated new tickets. |
| MinCloseIntervalMs | 200 | Minimum spacing between submissions, 50–60000 ms. Increase for stricter broker limits or other traffic. |
| AllowDemo | false | Set true only for the intended Demo profile. |
| DemoLogin | 0 | Exact numeric Demo login. |
| DemoServer | blank | Exact Demo broker server, including punctuation and case. |
| DemoCurrency | USD | Only USD Demo is supported. |
| DemoUSDThreshold | -900.00 | Editable USD value. |
| AllowLive | false | Keep false for all Demo work. |
| LiveLogin | 0 | Exact real-account login. |
| LiveServer | blank | Exact real-account server. |
| LiveCurrency | USC | Select USC or USD, matching the broker-reported currency. |
| LiveThreshold | -900.00 | Editable number in the selected Live currency. |

**USD Demo.** Enter AllowDemo=true, AllowLive=false, DemoLogin, DemoServer, DemoCurrency=USD and your DemoUSDThreshold. Leave Live details blank or zero. Click **ARM DEMO**. You may arm before 4:15 PM IST. Confirm `scope=SNAPSHOT_ONLY` in the arming message with the default setting.

**Live profiles for later review.** Keep execution disabled until the full isolated Demo and VPS checks pass. Use AllowDemo=false, AllowLive=true, LiveLogin and LiveServer exactly as reported. For Live USC choose USC, for example LiveThreshold=-2500 USC. For Live USD choose USD, for example -100 USD or 500 USD. There is no conversion. Changing the currency does not adjust the number. Verify the login, server, rule, currency, threshold and exit scope shown after **ARM LIVE**. **CONFIRM LIVE** within 15 seconds is mandatory. A Demo arm cannot authorize a real account. No login, server or password is filled automatically.

**Change settings without recompiling.** When idle, click DISARM. With the guard chart selected press **F7 in MT5** → Inputs. Edit the number or dropdown and click OK. Reinitialization clears the arm. Arm manually and verify the new effective settings in Experts. Do not change Inputs mid-batch.

## Exit rules

The guard first requires at least one open position. Let B be the unrounded basket and T the selected profile's threshold. The two profiles are independent. No scaling by balance, equity, lot size or account size occurs.

| Rule | Valid threshold | Qualifies when |
|---|---|---|
| AT_OR_ABOVE_THRESHOLD | Any finite number, including zero | B ≥ T |
| LOSS_BELOW_LIMIT_OR_PROFIT | Strictly negative and finite | B < T or B > 0 |

| Basket at T = −900 | At or above | Loss below limit or profit |
|---|---|---|
| −1500, −1000, −901 | Wait | Close |
| −900 exactly | Close | Wait |
| −899, −500, −100, 0 | Close | Wait |
| +1, +500, +1000 and higher | Close | Close |

At T = −250 the recovery rule waits at −251 and qualifies at −250. At +500 it waits at +499 and qualifies at +500. There is no profit ceiling. A nonnegative threshold prevents arming the second rule for that profile. With no positions, neither rule starts a cycle or changes the switch.

### Verify floating P/L

The EA sums **POSITION_PROFIT + POSITION_SWAP** once per open ticket, across all symbols, sides, magic numbers, winners, losers, manual and TWS positions. Pending orders, balance, equity, closed trades, historical charges, realized commissions and estimated closing fees are excluded. The comparison uses account units without rounding the basket to currency display digits. See [MT5 position properties](https://www.mql5.com/en/docs/constants/tradingconstants/positionproperties).

In a dry-run, compare the Experts timestamp, count and basket with a near-simultaneous **Toolbox → Trade** capture. Show Profit in deposit currency and Swap. Add each open row's profit and swap once. Check whether a displayed total already includes swap or other charges before using it. For example, +200 profit, +1 swap and −1101 profit give −900. The guard counts both tickets. Price changes during sequential reads, rounding, units and display filters can produce differences. Disarm and rearm in dry-run for a fresh sample. No real Trade tab comparison has been performed here. Execution prices, slippage, spreads and fees can change the realized result.

### Decimal precision

MT5 supplies binary doubles. The EA treats each profit, each swap and the threshold as separate decimal inputs. It uses two decimal places only if that representation converts back to the identical double. Otherwise it tries increasing significant precision from 1 through 17 digits and uses the first round-trip match. An invalid or unrepresentable field stops that sample from triggering. No fixed tolerance is applied.

It aligns the decimal scales, adds positive and negative magnitudes using decimal digits, then compares the two sides before and after subtracting the threshold. The comparison and logged basket use the same snapshot. For example, +0.10 +0.20 −0.30 is exactly zero under this policy. −500.01 −499.91 +99.92 is exactly −900 in any order. A genuine +0.000000000001 remains positive. The EA cannot recover decimals already lost or changed before the broker supplies a [double](https://www.mql5.com/en/docs/basis/types/double). A nonzero residue already in a single field can still matter. Test [MQL formatting](https://www.mql5.com/en/docs/common/printformat) on your build.

## Daily clock and dashboard

Production uses [TimeGMT()](https://www.mql5.com/en/docs/dateandtime/timegmt) plus 19,800 seconds. The shared window is **4:15 PM IST (16:15:00) inclusive to midnight exclusive** every day, including weekends. That is 10:45:00 UTC through 18:29:59 UTC. IST does not use a seasonal offset. Synchronize the VPS system clock and configure its actual local time zone and daylight-saving rules correctly. No broker timezone is used. Strategy Tester makes TimeGMT equal simulated server time. Such timestamps need a controlled UTC basis for clock testing. The EA refuses Windows execution arming in the tester.

A [50 ms timer](https://www.mql5.com/en/docs/eventfunctions/eventsetmillisecondtimer) services the dashboard and active execution. Idle basket decisions are due every two seconds, independent of market ticks. Events can be delayed or skipped if MT5 is busy. The first eligible sample must still satisfy the selected rule and all safeguards. No timing or fill speed is guaranteed.

The EA reads UTC immediately before and after collecting the basket. An actionable sample must start and end in the same open IST window on the same date, with no backward endpoint. A sample that starts at 16:14:59 and finishes at 16:15:00 is discarded. One immediate resample obtains fresh P/L and a fresh ticket list. Look for `DISCARD_SNAPSHOT` followed by the decision on the fresh sample. If the second sample also crosses a boundary, it is discarded too. A sample crossing midnight cannot authorize a close. Rollover runs on the next timer event. The EA still checks time and authorization before each close or switch action. Sequential reads are not an atomic broker snapshot.

Look for **WAITING FOR 4:15 PM IST** when armed early. Use the UTC, IST, IST_date and window fields in the message, independently of the Experts Time column. The simulated clock produced this message.

```text
BCG DRY UTC=10:45:00 IST=16:15:00 window=OPEN mode=DEMO currency=USD positions=4 basket=-56.70 threshold=-900.00 rule=AT_OR_ABOVE_THRESHOLD decision=WOULD_CLOSE_THEN_DISABLE_ALGO event=WINDOW_CHANGED IST_date=2026.12.14
```

The log records monitoring start, changes of decision or window, submissions, responses, cleanup and faults. The dashboard updates the floating display even when the decision is unchanged. It shows profile, rule, time, permissions, progress and last result. Yellow indicates waiting or work, green confirms success and red marks faults or late exposure. Enlarge a narrow chart to read clipped values. Pass 0 is the original basket. Seen counts processed rows in the current pass, including skipped rejections. Sent counts submission attempts.

With continuous mode enabled, an idle authorized session waits through midnight for the next 4:15 PM IST window. If disabled, a new daily arm is required. Removal, reinitialization, changing Inputs or accounts, terminal or VPS restart, disarm, success and faults never restore authorization. No software can keep monitoring when MT5 is stopped.

## Closing and review

Only non-FIFO retail hedging accounts qualify. The EA snapshots all position tickets and identifiers, rechecks the intended ticket, side, symbol and current volume, and sends only [position-specific closing deals](https://www.mql5.com/en/docs/constants/structures/mqltraderequest). Correct ticket-close behavior still depends on the broker. The guard does not submit entry requests, increase or reverse positions, manage pending orders or modify TWS. It prefers IOC, falls back to FOK where supported and requests 20 points deviation where applicable.

Once qualified, the batch stays authorized even if profit falls. The guard sends at most one [asynchronous request](https://www.mql5.com/en/docs/trading/ordersendasync) at a time. It tracks request ID, ticket, comment, final order history, remaining volume and disappearance. Partial fills require order evidence and verified volume reduction before another request. The same session, identity, permissions, connection, window and terminal gates apply throughout. A disconnect or loss of permission pauses further closes. An interrupted day or identity change during closing is a fault. Late replies can still arrive. The fault path observes them read-only for up to 30 seconds while attached.

### Ticket failures and remaining exposure

Each ticket has a four-attempt budget per pass, including quote preparation. A conclusive refusal, repeated local failure such as missing quotes, or a reconciled partial fill with lots still open can exhaust that budget. The EA logs **QUARANTINED** with cycle, ticket, [position identifier](https://www.mql5.com/en/docs/constants/tradingconstants/positionproperties), volume remaining at failure and reason, then proceeds to other eligible tickets. A missing volume is marked UNKNOWN. Quarantined ticket numbers and identifiers are skipped throughout cleanup. Any quarantine retains the review markers, prohibits OFF and ends as **INCOMPLETE**, even if the failed position later disappears externally.

A partial fill needs final order history linked to the same position and a volume reduction matching the confirmed lots. A 10⁻⁹ lot tolerance is used solely for volume reconciliation. A locally unchanged volume can lag the transaction. Conflicting evidence never authorizes a retry. See [asynchronous trade callbacks](https://www.mql5.com/en/docs/event_handlers/ontradetransaction) and [server result codes](https://www.mql5.com/en/docs/constants/errorswarnings/enum_trade_return_codes).
Unknown dispatch, conflicting evidence and missing proof hold all subsequent requests. The EA faults after 30 seconds without proof during connected reconciliation. Explicit trading authorization refusals and identity changes stop the batch. A temporary connection or permission loss on the running terminal pauses new submissions. Reconciliation after a fault is read-only.
### Which positions can close

| Input and log | What happens after the qualifying snapshot |
|---|---|
| `IncludeNewPositions=false` · `SNAPSHOT_ONLY` | Finish original tickets only. If positions remain, log STILL_OPEN ticket details, leave them untouched, retain review markers and keep Algo Trading unchanged. Exposure detected in Options before OK stops the switch attempt. |
| `IncludeNewPositions=true` · `ACCOUNT_WIDE_CLEANUP` | Authorize up to three extra passes for later positions across all symbols, including manual entries and positions that would not trigger the rule. Cleanup after a cancelled OFF attempt shares the same budget. Failed identities stay excluded. |

For example, under LOSS_BELOW_LIMIT_OR_PROFIT with a −900 threshold, an original +10 basket can trigger. If a new −100 ticket then appears, the default leaves that later ticket open, keeps the switch unchanged and reports incomplete closure. The opt-in can close both. Neither setting freezes TWS or prevents server-side fills.

## How the Windows OFF operation works

The guard uses Windows system APIs inside its own desktop MT5 process. There is no keyboard, mouse, screen-coordinate, second program or blind toggle path. Keep this dedicated terminal free of other dialogs. Do not interact with Options while the EA is checking or closing. The Options dialog can appear briefly. Automated access depends on the installed MT5 interface and may fail.

1. **Probe before arming for execution.** Dry-run skips the entire Windows path. For execution, a manual arm identifies this process, its docked chart, root window and enabled native **Tools → Options** menu. The EA opens the owned Options dialog, checks its English caption, the visible two-state **Allow algorithmic trading** checkbox in its checked state, the terminal ON flag, OK and Cancel. It restores the original page after a successful page search and uses Cancel. It waits for the main window to be usable and validates the session again before arming. The probe never unchecks the switch or presses OK.
2. **Find the right page.** A visible unique matching control can work directly. If it is hidden on another standard property page, the EA verifies the [property sheet tab handle](https://learn.microsoft.com/en-us/windows/win32/controls/psm-gettabcontrol), [selects pages by index](https://learn.microsoft.com/en-us/windows/win32/controls/psm-setcursel), reads the selected index and checks [the current page](https://learn.microsoft.com/en-us/windows/win32/controls/psm-getcurrentpagehwnd) and checkbox ancestry. Up to 24 pages are supported. At shutdown it tries the proven page first, then revalidates the actual controls. Delayed opening or visibility is allowed within a six-second deadline at each opening. A transient modal at trigger time gets a bounded wait with fresh basket samples. Unsupported controls, wrong ownership, an unresponsive dialog or a persistent obstruction can block execution. The guard will not guess a tab number or dismiss unrelated dialogs.
3. **Request OFF once.** After reconciling the batch, require no quarantined ticket or outstanding request and zero open positions. If already OFF, verify and leave it alone. Otherwise re-open Options, verify the controls, [assign unchecked](https://learn.microsoft.com/en-us/windows/win32/controls/bm-setcheck), read back unchecked, then submit one [verified OK command](https://learn.microsoft.com/en-us/windows/win32/menurc/wm-command). Recheck the account, window, terminal, permissions and flat state at the writes. Under the default, new exposure before commit stops the shutdown attempt. Only the explicit account-wide setting permits further cleanup after a confirmed cancellation and a fresh ON session check. A failed or ambiguous commit is never repeated.
4. **Prove the result.** Read position count and the terminal Algo flag immediately after the command. Check again after at least 100 ms, allowing up to two seconds for the dialog to close and the terminal to report OFF. Only confirmed OFF and a fresh flat check with review files cleared can yield **COMPLETED - ALGO OFF**. A changed state, missing proof or new position at commit requires review.

**Residual race.** MT5 has no atomic operation here that freezes entries, closes all tickets and switches global trading OFF together. TWS can submit before shutdown, and an in-flight deal, another terminal, manual action or pending order can create exposure during or after the final checks. A post-commit fill can leave an open position with Algo Trading OFF. There is no automatic re-enable or corrective entry. Inspect **Trade, History, Experts and Journal** even after a completed cycle. An ignored or failed switch change can also leave Algo Trading ON after positions close. A successful preflight cannot guarantee the next UI operation. Custom controls, translated labels, a different terminal build, a locked desktop or RDP disconnect may affect behavior. If Options remains open after a failure, inspect it and cancel uncommitted changes.

**After completion.** Experts records the verified UTC and IST date and time, with the IST timestamp also on the dashboard. While attached, connected and still tracking that completed session, the guard checks for returning exposure without sending trades. If observed, a red **EXPOSURE AFTER OFF - REVIEW** warning replaces completion, and Experts logs `WARNING EXPOSURE_AFTER_OFF`, verification and observation times, switch state and ticket details. Inspect Trade and History before rearming. The warning is latched until operator action or reinitialization. It does not reopen the completed cycle, recreate its markers or change Algo Trading. A position that opens and disappears between observations, during an outage or after monitoring ends can go unseen.

## Duplicate protection and recovery

The guard holds an exclusive local `MQL5\Files\BCG.exclusive` handle for the attachment, including dry-run. A second exclusive [FILE_COMMON handle](https://www.mql5.com/en/docs/files/fileopen) uses `BCG-LOGIN-SERVERHASH.lock` in `Terminal\Common\Files`. SERVERHASH is SHA-256 of the exact broker server encoded as UTF-8 including the terminating NUL. A file left on disk is harmless when there is no open handle. Do not delete lock files to bypass contention. This protects cooperating v2.01 and v2.02 installations sharing that folder, typically under one Windows profile. Different profiles, isolated Common folders, alternate server names, other machines and older builds in other installations are outside this lock. Global OFF affects only the operating terminal.

Before the first request, the EA also writes two review markers. Their exact names appear in Experts. On a fault, retain both until the broker history, open positions, outstanding requests and switch are reconciled. The local marker uses the legacy login-only name, so identical logins on different servers in the same data folder can conservatively block arming.

- Local marker in `MQL5\Files\BCG-review-LOGIN.txt`
- Shared marker in `Terminal\Common\Files\BCG-LOGIN-SERVERHASH.review`. From the standard MT5 data folder opened via File, go up to the Terminal folder and open Common → Files. Use the actual terminal common folder for nonstandard layouts.

After reconciliation, remove the guard from its chart and archive any remaining matching review markers from the originating data folder and the shared folder outside those locations. Reattach disarmed. Never clear them to force a retry. A failed preflight may leave no marker. Correct the cause and reinitialize. Successful cycles need no reinstallation or marker handling.

## Isolated Demo verification and removal

1. **Preview first.** Confirm USD, server, login, EA version, DryRun=true and AllowLive=false and IncludeNewPositions=false. Check both rules, negative, zero and positive recovery thresholds, an empty account, exact equality and both time boundaries using the log and Trade rows. Verify no guard deal and no switch change. Comparing the clock alone cannot verify OFF.
2. **Attended execution requires separate authorization.** Use an isolated Demo with controlled hedge tickets and no unrelated exposure. Leave a different Options page selected and close the dialog before arming. With DryRun=false, arming can immediately close the entire qualifying account during the window. Check the preflight entry and absence of changes during that probe. Verify the final ticket histories, zero positions and zero requests before OFF, the actual global OFF indicator afterwards, zero positions again and unchanged pending orders. Save Experts and Journal output, timestamps, MT5 build, Inputs, Windows session state and screenshots. A later UI fault is an incomplete trial. In a separate authorized trial, check that a later position stays open with the default, causes an incomplete cycle and prevents OFF. Reconcile the markers before any further trial. Test opt-in cleanup separately if it will be used.
3. **Unattended trials remain separate.** Repeat with MT5 minimized, Windows locked and RDP disconnected in independent trials. Arm before the opening boundary, record the waiting state, keep Windows awake, logged in and connected, then inspect logs and broker evidence after reconnecting. Disconnect without signing out. A missed qualifying event is inconclusive. A connected-desktop success does not prove unattended behavior.
4. **Rearm without reinstalling.** After verified success, leave the guard attached. Only when other EAs are authorized to resume, the operator can restore global Algo Trading manually and then use ARM DEMO or both Live confirmation buttons for another cycle. Existing Inputs remain. Never enable global trading simply to inspect a shared terminal.
5. **Remove.** Click DISARM when idle. Reconcile any unfinished activity before removing only this EA from its dedicated chart. The MQ5 and EX5 may then be archived. Removal does not switch trading back on or edit TWS.

See [TEST_REPORT.md](TEST_REPORT.md) for reproducible development tests and outstanding checks, and [CHANGELOG.md](CHANGELOG.md) for the source-review mapping.
