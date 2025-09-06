# Repository Guidelines

## Project Structure & Module Organization
- `src/`: production Solidity code
  - `vault/`: `ControlledERC7575Vault`, `SingleStrategyVault`, `MetaVault`
  - `share/`: `MetaShare`
  - `interfaces/`: `IController`, `IERC7575Vault`, `IERC7575Share`, etc.
  - `utils/`: helpers like `tryGetAssetDecimals.sol`
- `tests/`: Foundry tests by type — `unit/`, `invariant/`, `fork/`, plus `helper/` and `harness/`.
- `script/`: deploy scripts (`Base.s.sol`, `Deploy.s.sol`).
- `lib/`: git submodules (`forge-std`, OpenZeppelin upgrades).
- `specs/`: whitepaper and contract specs. Build artifacts live in `out/`; config in `foundry.toml` (Solc 0.8.29, EVM "prague").

## Build, Test, and Development Commands
- Init deps: `git submodule update --init --recursive`
- Build: `forge build`
- Test (local): `forge test`
- Gas report: `forge test --gas-report`
- Coverage: `forge coverage`
- Lint/format: `forge fmt && forge lint` (CI runs `forge fmt --check && forge lint`)
- Local chain: `anvil`
- Deploy (local): `forge script script/Deploy.s.sol --broadcast --fork-url http://localhost:8545`
- Fork tests: set `ETH_RPC_URL=<mainnet>` or pass `--fork-url <rpc>` to `forge test`.

## Coding Style & Naming Conventions
- Solidity `pragma solidity 0.8.29`; follow Foundry fmt (4 spaces, 120 cols, double quotes, bracket spacing).
- Contracts/files: `PascalCase.sol`; interfaces prefixed `I...`.
- Tests: mirror contract names; end with `.t.sol`. Lints configured via `foundry.toml` (harness files are ignored).

## Testing Guidelines
- Framework: Foundry `forge-std/Test` + cheatcodes (`vm`).
- Structure: unit → `tests/unit/`, invariants → `tests/invariant/*.invariant.t.sol`, forks → `tests/fork/*.fork.t.sol`.
- Focus on edge cases (decimals, rounding to zero) and include gas assertions where meaningful. Generate coverage and review gas report for regressions.

## Commit & Pull Request Guidelines
- Use Conventional Commits: `feat:`, `fix:`, `refactor:`, `test:`, `docs:`, `chore:`, `style:` (matches current history).
- PRs must: describe intent and scope, link issues, include gas/coverage notes for core changes, update `specs/` if behavior changes, and pass CI.

## Security & Configuration Tips
- Copy `.env.example` to `.env`. Common vars: `MNEMONIC`/`ETH_FROM` (scripts), `API_KEY_ETHERSCAN`, `ETH_RPC_URL`.
- Never commit secrets. Prefer `--fork-url` or `rpc_endpoints` from `foundry.toml` for reproducible runs.
