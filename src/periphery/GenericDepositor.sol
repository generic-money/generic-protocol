// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.29;

import { SafeERC20, IERC20 } from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

import { IBridgeCoordinatorL1Outbound } from "../interfaces/IBridgeCoordinatorL1Outbound.sol";
import { IMetaShare } from "../interfaces/IMetaShare.sol";
import { IERC7575Vault } from "../interfaces/IERC7575Vault.sol";

// Helper contract to automate deposits into the system
contract GenericDepositor {
    using SafeERC20 for IERC20;

    IMetaShare public immutable shareToken;
    IBridgeCoordinatorL1Outbound public immutable bridgeCoordinator;

    error NoVaultForAsset();
    error AssetMismatch();
    error ZeroAssets();
    error ZeroShares();
    error ZeroReceiver();
    error MintAmountMismatch();

    constructor(IMetaShare _shareToken, IBridgeCoordinatorL1Outbound _bridgeCoordinator) {
        shareToken = _shareToken;
        bridgeCoordinator = _bridgeCoordinator;
    }

    // Deposit into controlled vault
    // For convenience to include all deposit cases
    // Caller must approve this contract to spend `assets` amount of the vault's asset beforehand
    function deposit(IERC20 asset, uint256 assets) external returns (uint256 shares) {
        shares = _deposit(asset, assets, msg.sender);
    }

    function mint(IERC20 asset, uint256 shares) external returns (uint256 assets) {
        assets = _mint(asset, shares, msg.sender);
    }

    // Deposit into vault and bridge the shares to another chain
    function depositAndBridge(
        IERC20 asset,
        uint256 assets,
        uint16 bridgeType,
        uint256 chainId,
        bytes32 remoteRecipient,
        bytes calldata bridgeParams
    )
        external
        payable
        returns (uint256 shares, bytes32 messageId)
    {
        shares = _deposit(asset, assets, address(this));
        messageId = _bridge(shares, bridgeType, chainId, msg.sender, remoteRecipient, bridgeParams);
    }

    function mintAndBridge(
        IERC20 asset,
        uint256 shares,
        uint16 bridgeType,
        uint256 chainId,
        bytes32 remoteRecipient,
        bytes calldata bridgeParams
    )
        external
        payable
        returns (uint256 assets, bytes32 messageId)
    {
        assets = _mint(asset, shares, address(this));
        messageId = _bridge(shares, bridgeType, chainId, msg.sender, remoteRecipient, bridgeParams);
    }

    // Predeposit shares to be bridged later
    function depositAndPredeposit(
        IERC20 asset,
        uint256 assets,
        bytes32 chainNickname,
        bytes32 remoteRecipient
    )
        external
        returns (uint256 shares)
    {
        shares = _deposit(asset, assets, address(this));
        _predeposit(chainNickname, msg.sender, remoteRecipient, shares);
    }

    function mintAndPredeposit(
        IERC20 asset,
        uint256 shares,
        bytes32 chainNickname,
        bytes32 remoteRecipient
    )
        external
        returns (uint256 assets)
    {
        assets = _mint(asset, shares, address(this));
        _predeposit(chainNickname, msg.sender, remoteRecipient, shares);
    }

    function _deposit(IERC20 asset, uint256 assets, address receiver) internal returns (uint256 shares) {
        IERC7575Vault vault = IERC7575Vault(shareToken.vault(address(asset)));
        require(address(vault) != address(0), NoVaultForAsset());
        require(vault.asset() == address(asset), AssetMismatch());
        require(assets > 0, ZeroAssets());
        require(receiver != address(0), ZeroReceiver());

        asset.safeTransferFrom(msg.sender, address(this), assets);
        asset.forceApprove(address(vault), assets);

        shares = IERC7575Vault(vault).deposit(assets, receiver);
    }

    function _mint(IERC20 asset, uint256 shares, address receiver) internal returns (uint256 assets) {
        IERC7575Vault vault = IERC7575Vault(shareToken.vault(address(asset)));
        require(address(vault) != address(0), NoVaultForAsset());
        require(vault.asset() == address(asset), AssetMismatch());
        require(shares > 0, ZeroShares());
        require(receiver != address(0), ZeroReceiver());

        assets = vault.previewMint(shares);

        asset.safeTransferFrom(msg.sender, address(this), assets);
        asset.forceApprove(address(vault), assets);

        require(vault.mint(shares, receiver) == assets, MintAmountMismatch());
    }

    function _bridge(
        uint256 shares,
        uint16 bridgeType,
        uint256 chainId,
        address onBehalf,
        bytes32 remoteRecipient,
        bytes calldata bridgeParams
    )
        internal
        returns (bytes32 messageId)
    {
        IERC20(address(shareToken)).forceApprove(address(bridgeCoordinator), shares);
        messageId = bridgeCoordinator.bridge{
            value: msg.value
        }(bridgeType, chainId, onBehalf, remoteRecipient, shares, bridgeParams);
    }

    function _predeposit(
        bytes32 chainNickname,
        address onBehalf,
        bytes32 remoteRecipient,
        uint256 shares
    )
        internal
    {
        IERC20(address(shareToken)).forceApprove(address(bridgeCoordinator), shares);
        bridgeCoordinator.predeposit(chainNickname, onBehalf, remoteRecipient, shares);
    }
}
