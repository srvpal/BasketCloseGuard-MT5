# Verification report: BasketCloseGuard v2.02

## Offline checks

The v2.02 package supplied a dependency-free simulation harness. We reran the full suite against the unchanged MQL5 source using Node.js 24.24.0. All **613** regression scenarios passed and the generated log matched the supplied output (ignoring line endings). The v2.02 suite includes 558 historical v2.01 cases and 55 added cases. The earlier 300-case and 558-case historical suites were separately reproduced against their original source snapshots; their counts overlap with the current regression suite.

```bash
node mock-tests.js BasketCloseGuard.mq5
```

See [results.txt](results.txt) for the recorded case-level output. The harness executes mechanically translated MQL5 logic against simulated responses. It does not exercise native MQL5 compilation, real broker order routing or actual Win32 controls.

An additional review tested 275 scenarios using the same simulator: 264 combinations of three account/currency profiles, two exit rules, eleven monetary totals and four IST boundaries; eight return-of-exposure scenarios; and three Windows UI failure scenarios. All returned the expected behavior. These include fault paths where shutdown was deliberately prevented.

## Observed attended Demo integration

On 15 December 2026 the EA was loaded in an Exness USD Demo hedging terminal on a Windows VPS. The dashboard demonstrated the 16:15 IST start, dry-run classification, authorized execution, and automatic terminal Algo Trading shutdown. Following a qualifying cycle, the dashboard reported 5 resolved positions, zero open positions and verified OFF at 18:49:15 IST. The MT5 Trade tab was empty and its toolbar independently showed Algo Trading off. Private screenshots and trading account identifiers are excluded.

## Scope limits

- No Live trading or broker-wide compatibility claim is made.
- Disconnected RDP, locked desktop and minimized-window shutdown need separate execution tests.
- A missing quote or rejected/partial close can leave positions unresolved. The guard records faults and does not claim successful shutdown without confirming flat and off.
- Later executions from existing orders or another system can create exposure after the final confirmation. The guard can detect observable returning exposure and warn; it does not automatically re-enable trading.
- The fixed IST window and decision rules are validated in simulations; real terminal clock accuracy depends on the host system clock.
- Current release source and harness are provided for reproducibility. Historical release files are not bundled.

See [SETUP.md](SETUP.md) for operational precautions and testing instructions.
