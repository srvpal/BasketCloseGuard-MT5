# BasketCloseGuard MT5

**Version 2.02 | Personal engineering project**

BasketCloseGuard is a standalone MetaTrader 5 Expert Advisor for managing existing positions after a configured daily time window opens. I developed and refined it with OpenAI Codex for my own trading workflow. The project demonstrates requirements engineering, AI-assisted development, code review, regression testing, and hands-on integration testing.

## What it does

- Monitors combined floating profit and swap across open positions from 16:15 IST until midnight IST, on a two-second idle timer.
- Supports configurable thresholds and two exit rules: at or above a threshold, or strictly below a negative limit or strictly above zero.
- Supports explicitly authorized USD Demo and USD/USC Live hedging accounts. Dry-run is the default; Live execution is disabled by default.
- Closes existing positions by ticket, reconciles asynchronous broker responses, handles partial fills, and bounds retries. It does not open new positions or modify pending orders.
- Offers snapshot-only closing by default and optional bounded cleanup of newly opened positions.
- Verifies that the account is flat and uses Windows system APIs to turn global Algo Trading off in the operating terminal. No external helper or PowerShell session is required.
- Includes account identity checks, duplicate-instance protection, review markers, and an on-chart dashboard.

## Repository

| File | Purpose |
|---|---|
| [BasketCloseGuard.mq5](BasketCloseGuard.mq5) | MQL5 EA source |
| [SETUP.md](SETUP.md) | Installation, inputs, operation, safeguards and Demo checklist |
| [mock-tests.js](mock-tests.js) | Dependency-free Node.js simulation harness |
| [results.txt](results.txt) | Recorded simulation output |
| [TEST_REPORT.md](TEST_REPORT.md) | Test method, results and limitations |
| [CHANGELOG.md](CHANGELOG.md) | Version history |

## Reproduce the regression suite

Use Node.js 24 (no external dependencies). From the repository root:

```bash
node mock-tests.js BasketCloseGuard.mq5
```

The suite translates the EA's supported MQL5 subset into JavaScript and exercises simulated account data, clock boundaries, ticket execution, retries, Windows controls, and file locks. It does not connect to MetaTrader or place trades. Expected final result: **613 passed**.

## Verification

The offline suite was reproduced with 613 passing cases, and a further independent review exercised 275 additional simulated scenarios. On 15 December 2026, an attended Exness USD Demo test on a Windows VPS showed five positions resolved, zero remaining positions, and the actual terminal's Algo Trading switch off.

The test demonstrates one successful attended Demo cycle. Broker compatibility, actual Live execution, and unattended shutdown while Remote Desktop is disconnected or Windows is locked are not established. A concurrent fill, a market closure, rejected requests, or an inaccessible Windows Options dialog may prevent successful shutdown. The EA cannot guarantee an exit price or freeze other trading systems. Review the setup and limitations before testing. No financial performance or profitability is claimed.

## Development approach

I defined the behavior, used Codex to implement and iterate on the MQL5 and JavaScript sources, reviewed simulation results, tested the compiled EA on my Demo VPS, and refined safeguards based on observed failures. Earlier versions used a separate helper; v2.02 consolidates the required behavior into one EA using standard Windows libraries. Account details, live credentials, third-party EA code and private trading screenshots are excluded.

## Safety

This repository is a technical portfolio project. Review the source, compile in MetaEditor, and begin with `DryRun=true` and `AllowLive=false` on an isolated Demo account. See [SETUP.md](SETUP.md). Actual trading has financial risk.
