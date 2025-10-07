// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.29;

import { Test } from "forge-std/Test.sol";

import { IERC20Errors } from "@openzeppelin/contracts/interfaces/draft-IERC6093.sol";
import { Ownable } from "@openzeppelin/contracts/access/Ownable.sol";

import { MetaShare, ERC20Mintable, IController } from "../../src/share/MetaShare.sol";
import { IERC20Mintable } from "../../src/interfaces/IERC20Mintable.sol";

abstract contract MetaShareTest is Test {
    MetaShare share;

    address owner = makeAddr("owner");

    function setUp() public virtual {
        share = new MetaShare(owner, "name", "symbol");
    }
}

contract MetaShare_Constructor_Test is MetaShareTest {
    function test_shouldSetsInitialValues() public {
        address otherOwner = makeAddr("otherOwner");
        share = new MetaShare(otherOwner, "name", "symbol");

        assertEq(share.owner(), otherOwner);
        assertEq(share.name(), "name");
        assertEq(share.symbol(), "symbol");
        assertEq(share.decimals(), 18);
        assertEq(share.totalSupply(), 0);
    }

    function test_shouldRevert_whenZeroOwner() public {
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableInvalidOwner.selector, address(0)));
        share = new MetaShare(address(0), "name", "symbol");
    }
}

contract MetaShare_Vault_Test is MetaShareTest {
    function setUp() public override {
        super.setUp();

        // Default mock to return zero address for any asset
        vm.mockCall(owner, abi.encodeWithSelector(IController.vaultFor.selector), abi.encode(address(0)));
    }

    function testFuzz_shouldReturnZeroAddress_whenNoVaultSet(address asset) public view {
        assertEq(share.vault(asset), address(0));
    }

    function testFuzz_shouldReturnVault(address asset, address vault) public {
        vm.assume(asset != address(0));
        vm.assume(vault != address(0));

        vm.mockCall(owner, abi.encodeWithSelector(IController.vaultFor.selector, asset), abi.encode(vault));

        vm.expectCall(owner, abi.encodeWithSelector(IController.vaultFor.selector, asset));

        assertEq(share.vault(asset), vault);
    }
}

contract MetaShare_SupportsInterface_Test is MetaShareTest {
    bytes4 constant INTERFACE_ID_ERC165 = 0x01ffc9a7;
    bytes4 constant INTERFACE_ID_ERC20 = 0x36372b07;
    bytes4 constant INTERFACE_ID_ERC7575_SHARE = 0xf815c03d;

    function test_shouldSupportIERC165() public view {
        assertTrue(share.supportsInterface(INTERFACE_ID_ERC165));
    }

    function test_shouldSupportIERC20() public view {
        assertTrue(share.supportsInterface(INTERFACE_ID_ERC20));
    }

    function test_shouldSupportIERC7575Share() public view {
        assertTrue(share.supportsInterface(INTERFACE_ID_ERC7575_SHARE));
    }

    function testFuzz_shouldNotSupportRandomInterface(bytes4 interfaceId) public view {
        vm.assume(interfaceId != INTERFACE_ID_ERC165);
        vm.assume(interfaceId != INTERFACE_ID_ERC20);
        vm.assume(interfaceId != INTERFACE_ID_ERC7575_SHARE);

        assertFalse(share.supportsInterface(interfaceId));
    }
}
