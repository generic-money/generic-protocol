# Repository Guidelines

## Protocol Snapshot
GUSD is a fully collateralised, omnichain stablecoin minted on Ethereum and mirrored to rollups via LayerZero. Three isolated ERC-4626 vaults hold USDC, USDT, and USDS, enforcing hard caps, deterministic mint/redeem bands, and circuit breakers. Yield harvested from whitelisted L1 strategies is rebated by minting additional GUSD and bridging it pro rata, so every integration must preserve canonical supply discipline.

## Project Structure & Module Organization
- `src/vault/`: vault primitives (`ControlledERC7575Vault`, `SingleStrategyVault`, `GenericVault`) that manage caps, fees, and strategy hooks.
- `src/share/GenericShare.sol`: share logic mirroring ERC-4626 supply accounting.
- `src/interfaces/`: protocol-wide contracts (`IController`, `IERC7575Vault`, `IERC7575Share`).
- `src/utils/`: helpers such as `tryGetAssetDecimals.sol` for cross-asset math.
- `tests/`: `unit/` and `invariant/` suites plus fork scenarios; common harnesses reside in `tests/helper/` and `tests/harness/`.
- `script/`: deployment flows (`Base.s.sol`, `Deploy.s.sol`); artifacts emit into `out/`; Foundry settings live in `foundry.toml` (Solc 0.8.29, EVM `prague`).

## Build, Test, and Development Commands
- Initialise submodules once: `git submodule update --init --recursive`.
- Compile with `forge build`; re-run after updating remappings or strategy ABIs.
- Execute `forge test` locally; add `--gas-report` to capture regression baselines and `--fork-url <rpc>` for mainnet state.
- Use `forge coverage` before PRs touching core math or access control.
- Spin up local chain via `anvil`; deploy smoke-tests using `forge script script/Deploy.s.sol --broadcast --fork-url http://localhost:8545`.

## Coding Style & Naming Conventions
Adhere to `pragma solidity 0.8.29`. Formatting is enforced by `forge fmt` (4-space indent, 120-column wrap, double quotes, bracket spacing). Contracts use PascalCase (`GenericVault.sol`); interfaces are prefixed with `I`. Keep modifiers and events grouped, include NatSpec on external functions, and prefer unchecked blocks only when justified in comments.

## Testing Guidelines
Tests extend `forge-std/Test` and rely on cheatcodes (`vm`). Name suites after the contract (`GenericVault.t.sol`, `GenericVaultInvariant.invariant.t.sol`). Exercise decimal edge cases, circuit-breaker paths, and mint/redeem price bands. Fork tests require `ETH_RPC_URL` exports. Gas assertions belong in unit tests where behaviour is deterministic; invariants should target cap enforcement and pause semantics.

## Commit & Pull Request Guidelines
Use Conventional Commits (`feat:`, `fix:`, `refactor:`, `test:`, `docs:`, `chore:`, `style:`). PRs must explain scope, link tracking issues, summarise gas and coverage deltas, and mention spec updates (e.g., amending `specs/whitepaper-0.4.md`). Confirm CI (`forge fmt --check`, `forge lint`, `forge test`) before requesting review and note any outstanding security questions.

## Security & Configuration Tips
Duplicate `.env.example` -> `.env` for `MNEMONIC`, `ETH_FROM`, `API_KEY_ETHERSCAN`, `ETH_RPC_URL`. Never commit secrets; prefer CLI flags or `foundry.toml` `rpc_endpoints`. Align vault caps and emergency pause changes with on-chain governance timelock expectations, and document deviations in `specs/`.
