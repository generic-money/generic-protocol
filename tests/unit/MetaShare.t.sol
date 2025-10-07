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

contract MetaShare_Mint_Test is MetaShareTest {
    function testFuzz_shouldMint_whenOwner(address to, uint256 amount) public {
        vm.assume(to != address(0));

        vm.prank(owner);
        share.mint(to, amount);

        assertEq(share.totalSupply(), amount);
        assertEq(share.balanceOf(to), amount);
    }

    function testFuzz_shouldEmit_Mint(address to, uint256 amount) public {
        vm.assume(to != address(0));

        vm.expectEmit();
        emit IERC20Mintable.Mint(to, amount);

        vm.prank(owner);
        share.mint(to, amount);
    }

    function testFuzz_shouldRevert_whenNotOwner(address notOwner) public {
        vm.assume(notOwner != owner && notOwner != address(0));

        vm.prank(notOwner);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, notOwner));
        share.mint(makeAddr("to"), 1);
    }

    function test_shouldRevert_whenToZero() public {
        vm.prank(owner);
        vm.expectRevert(abi.encodeWithSelector(IERC20Errors.ERC20InvalidReceiver.selector, address(0)));
        share.mint(address(0), 1);
    }
}

contract MetaShare_Burn_Test is MetaShareTest {
    address from = makeAddr("from");
    address spender = from;
    uint256 initialBalance = 100 ether;

    function setUp() public override {
        super.setUp();

        vm.prank(owner);
        share.mint(from, initialBalance);
    }

    function testFuzz_shouldBurn_whenOwner(uint256 amount) public {
        amount = bound(amount, 0, initialBalance);

        vm.prank(owner);
        share.burn(from, spender, amount);

        assertEq(share.totalSupply(), initialBalance - amount);
        assertEq(share.balanceOf(from), initialBalance - amount);
    }

    function test_shouldSpendAllowance() public {
        uint256 amount = initialBalance / 2;
        spender = makeAddr("spender");

        vm.prank(from);
        share.approve(spender, amount);

        vm.prank(owner);
        share.burn(from, spender, amount);

        assertEq(share.totalSupply(), initialBalance - amount);
        assertEq(share.balanceOf(from), initialBalance - amount);
        assertEq(share.allowance(from, spender), 0);
    }

    function testFuzz_shouldEmit_Burn(uint256 amount) public {
        amount = bound(amount, 0, initialBalance);

        vm.expectEmit();
        emit IERC20Mintable.Burn(from, amount);

        vm.prank(owner);
        share.burn(from, spender, amount);
    }

    function testFuzz_shouldRevert_whenNotOwner(address notOwner) public {
        vm.assume(notOwner != owner && notOwner != address(0));

        vm.prank(notOwner);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, notOwner));
        share.burn(from, spender, 1);
    }

    function test_shouldRevert_whenFromZero() public {
        vm.prank(owner);
        vm.expectRevert(abi.encodeWithSelector(IERC20Errors.ERC20InvalidSender.selector, address(0)));
        share.burn(address(0), spender, 1);
    }

    function testFuzz_shouldRevert_whenInsufficientBalance(uint256 amount) public {
        amount = bound(amount, initialBalance + 1, type(uint256).max);

        vm.prank(owner);
        vm.expectRevert(
            abi.encodeWithSelector(IERC20Errors.ERC20InsufficientBalance.selector, from, initialBalance, amount)
        );
        share.burn(from, spender, amount);
    }

    function test_shouldRevert_whenSpenderNotApproved() public {
        spender = makeAddr("spender");

        vm.expectRevert(
            abi.encodeWithSelector(IERC20Errors.ERC20InsufficientAllowance.selector, spender, 0, initialBalance)
        );
        vm.prank(owner);
        share.burn(from, spender, initialBalance);
    }
}

contract MetaShare_RenounceOwnership_Test is MetaShareTest {
    function test_shouldRevert_whenRenounceOwnership_whenOwner() public {
        vm.prank(owner);
        vm.expectRevert(ERC20Mintable.RenounceOwnershipDisabled.selector);
        share.renounceOwnership();
    }

    function testFuzz_shouldRevert_whenRenounceOwnership_whenNotOwner(address notOwner) public {
        vm.assume(notOwner != owner);

        vm.prank(notOwner);
        vm.expectRevert(ERC20Mintable.RenounceOwnershipDisabled.selector);
        share.renounceOwnership();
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
