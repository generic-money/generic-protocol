// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.29;

import { Test } from "forge-std/Test.sol";

import { Ownable } from "@openzeppelin/contracts/access/Ownable.sol";

import { GenericShare, IController } from "../../../src/share/GenericShare.sol";

abstract contract GenericShareTest is Test {
    GenericShare share;

    address owner = makeAddr("owner");

    function setUp() public virtual {
        share = new GenericShare(owner, "name", "symbol");
    }
}

contract GenericShare_Constructor_Test is GenericShareTest {
    function test_shouldSetsInitialValues() public {
        address otherOwner = makeAddr("otherOwner");
        share = new GenericShare(otherOwner, "name", "symbol");

        assertEq(share.owner(), otherOwner);
        assertEq(share.name(), "name");
        assertEq(share.symbol(), "symbol");
        assertEq(share.decimals(), 18);
        assertEq(share.totalSupply(), 0);
    }

    function test_shouldRevert_whenZeroOwner() public {
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableInvalidOwner.selector, address(0)));
        share = new GenericShare(address(0), "name", "symbol");
    }
}

contract GenericShare_Vault_Test is GenericShareTest {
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

contract GenericShare_SupportsInterface_Test is GenericShareTest {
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
