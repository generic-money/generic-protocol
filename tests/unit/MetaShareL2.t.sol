// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.29;

import { Test } from "forge-std/Test.sol";

import { Ownable } from "@openzeppelin/contracts/access/Ownable.sol";

import { MetaShareL2 } from "../../src/share/MetaShareL2.sol";

abstract contract MetaShareL2Test is Test {
    MetaShareL2 share;

    address owner = makeAddr("owner");

    function setUp() public virtual {
        share = new MetaShareL2(owner, "name", "symbol");
    }
}

contract MetaShareL2_Constructor_Test is MetaShareL2Test {
    function test_shouldSetsInitialValues() public {
        address otherOwner = makeAddr("otherOwner");
        share = new MetaShareL2(otherOwner, "name", "symbol");

        assertEq(share.owner(), otherOwner);
        assertEq(share.name(), "name");
        assertEq(share.symbol(), "symbol");
        assertEq(share.decimals(), 18);
        assertEq(share.totalSupply(), 0);
    }

    function test_shouldRevert_whenZeroOwner() public {
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableInvalidOwner.selector, address(0)));
        share = new MetaShareL2(address(0), "name", "symbol");
    }
}

contract MetaShareL2_SupportsInterface_Test is MetaShareL2Test {
    bytes4 constant INTERFACE_ID_ERC165 = 0x01ffc9a7;
    bytes4 constant INTERFACE_ID_ERC20 = 0x36372b07;

    function test_shouldSupportIERC165() public view {
        assertTrue(share.supportsInterface(INTERFACE_ID_ERC165));
    }

    function test_shouldSupportIERC20() public view {
        assertTrue(share.supportsInterface(INTERFACE_ID_ERC20));
    }

    function testFuzz_shouldNotSupportRandomInterface(bytes4 interfaceId) public view {
        vm.assume(interfaceId != INTERFACE_ID_ERC165);
        vm.assume(interfaceId != INTERFACE_ID_ERC20);

        assertFalse(share.supportsInterface(interfaceId));
    }
}
