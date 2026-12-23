# Assignment 3: Foundry Smart Contract Testing

This project demonstrates industry-standard Foundry testing practices using a small, purpose-built ETH Vault. It covers normal behavior, edge cases, fuzzing, invariants, access control, events, ETH transfers, reentrancy, and rejected ETH transfers.

The Counter example is intentionally replaced by the testing-focused `EthVault` implementation. All tests run locally and do not require an RPC endpoint or live network deployment.

## ETH Vault overview

`EthVault` records a separate ETH balance for every depositor. Depositors fund the vault with `deposit()`, and only the account that owns a balance can withdraw it with `withdraw(amount)`.

The contract also provides:

- an immutable `owner`,
- an owner-controlled pause switch,
- per-account balance accounting,
- contract and account balance view helpers,
- custom errors, and
- emitted deposit, withdrawal, pause, and unpause events.

The vault does not accept plain Ether through `receive()`. Callers must use `deposit()` so their balance is explicitly recorded. This prevents an accidental transfer from being accepted without accounting.

## Security behavior

### Access control

Only the account that deployed `EthVault` can pause or unpause it. Owner checks use `NotOwner()`. The vault owner cannot withdraw another account's balance.

### Reentrancy protection

`withdraw()` uses `nonReentrant` as its first modifier. Nested withdrawal attempts while the lock is active revert with `ReentrantCall()`. The reentrancy test demonstrates this using a malicious contract that attempts to withdraw from its receive function.

### Checks-effects-interactions

Before an external transfer, `withdraw()` validates the amount and available balance, then decrements the account's recorded balance and emits `Withdrawn`. The low-level call occurs last. If the recipient rejects Ether, `TransferFailed()` reverts the call, including the balance update and event.

### Pausing

When paused, deposits and withdrawals revert with `VaultPaused()`. The owner may restore normal operation with `unpause()`.

## Custom errors

- `NotOwner()` — a pause operation came from a non-owner.
- `ZeroAmount()` — deposit or withdrawal amount is zero.
- `InsufficientBalance(available, required)` — a withdrawal exceeds an account's balance.
- `VaultPaused()` — a deposit or withdrawal was attempted while paused.
- `ReentrantCall()` — a nested call reached the reentrancy guard.
- `TransferFailed()` — Ether transfer to the caller failed.
- `DirectDepositNotAllowed()` — Ether was sent without `deposit()`.

## Events

- `Deposited(account, amount)` — a depositor added ETH.
- `Withdrawn(account, amount)` — a depositor withdrew ETH.
- `Paused(account)` — the owner paused deposits and withdrawals.
- `Unpaused(account)` — the owner resumed deposits and withdrawals.

## Project structure

```text
03-Testing/
├── .env.example
├── .gitignore
├── foundry.toml
├── lib/
│   └── forge-std/
├── script/
│   └── DeployEthVault.s.sol
├── src/
│   └── EthVault.sol
├── test/
│   └── EthVault.t.sol
└── README.md
```

## Prerequisites

Install Foundry:

```shell
forge --version
anvil --version
```

No third-party Solidity dependencies are required beyond the included `forge-std` library.

## Commands

Run all commands from `03-Testing`.

Format the project:

```shell
forge fmt
```

Compile all contracts and scripts:

```shell
forge build
```

Run the complete suite:

```shell
forge test
```

Run verbose test output:

```shell
forge test -vv
```

## Unit test coverage

`test/EthVault.t.sol` verifies:

- constructor owner assignment,
- deposits and per-account balances,
- exact ETH transfer on withdrawal,
- rejected direct ETH deposits,
- zero deposits and withdrawals,
- insufficient and overdraw attempts,
- pause and unpause behavior,
- non-owner pause attempts,
- deposit and withdrawal rejection while paused,
- custom-error and event behavior,
- reverted ETH transfers and accounting rollback,
- reentrancy blocking,
- fuzzed deposits,
- fuzzed multi-user accounting,
- fuzzed withdrawals, and
- fuzzed overdraw protection.

## Fuzz testing

The fuzz tests generate bounded ETH amounts and check invariants:

- deposited balances match the vault balance,
- one or two user balances equal total accounting,
- a valid withdrawal leaves `deposited - withdrawn` in both the account and vault,
- an overdraw leaves the original balance unchanged, and
- deposits never create negative or inconsistent balances.

## Invariant testing

`EthVaultInvariantTest` uses `EthVaultHandler` to drive deposits and withdrawals across three deterministic actors.

The suite checks:

- the vault's actual ETH balance equals ghost net deposits minus ghost withdrawals,
- the vault balance equals the sum of all user balances, and
- individual account balances remain non-negative.

Foundry's invariant runner repeatedly applies handler functions and runs these properties after each sequence.

## Malicious contract testing

The test file includes two malicious or defensive helper contracts:

- `ReentrantDeposit` deposits ETH and attempts a nested withdrawal from `receive()`.
- `RejectedEtherRecipient` reverts from `receive()` while attempting to receive a withdrawal.

These tests prove that the guard blocks nested calls and that a rejected ETH transfer reverts the balance and event changes.

## Local environment

Copy `.env.example` when using Foundry scripts locally:

```powershell
Copy-Item .env.example .env
```

Placeholders:

- `PRIVATE_KEY` — a disposable local private key only.
- `RPC_URL` — a local RPC endpoint such as `http://127.0.0.1:8545`.

Never add a real private key to `.env.example`, source control, or the README. `.gitignore` excludes `.env` and `.env.*` while retaining `.env.example`.

The project tests do not need `.env` or a live RPC endpoint.

## Optional local deployment

To test deployment locally:

```shell
anvil
```

Use a disposable Anvil account and RPC endpoint, then run:

```powershell
forge script script/DeployEthVault.s.sol:DeployEthVault --rpc-url http://127.0.0.1:8545 --broadcast
```

No live-network deployment is required for this assignment.

## Security limitations

This is an educational ETH Vault and testing demonstration, not a production custody system. It has no yield strategy, upgrade mechanism, withdrawal queue, fee model, token support, or professional threat model. Passing these tests does not replace independent review or a professional security audit.
