// SPDX-License-Identifier: AGPL-3.0-or-later
pragma solidity 0.8.29;

import { Test } from "forge-std/Test.sol";

import { IERC20Errors } from "@openzeppelin/contracts/interfaces/draft-IERC6093.sol";

import { USDM, Ownable, IUSDM, IController } from "../../src/USDM.sol";

abstract contract USDMTest is Test {
    USDM usdm;

    address owner = makeAddr("owner");

    function setUp() public virtual {
        usdm = new USDM(owner);
    }

}

contract USDM_Constructor_Test is USDMTest {

    function test_shouldSetsInitialValues() public {
        address otherOwner = makeAddr("otherOwner");
        usdm = new USDM(otherOwner);

        assertEq(usdm.owner(), otherOwner);
        assertEq(usdm.name(), "USDM Stablecoin");
        assertEq(usdm.symbol(), "USDM");
        assertEq(usdm.decimals(), 18);
        assertEq(usdm.totalSupply(), 0);
    }

    function test_shouldRevert_whenZeroOwner() public {
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableInvalidOwner.selector, address(0)));
        usdm = new USDM(address(0));
    }

}

contract USDM_Mint_Test is USDMTest {

    function testFuzz_shouldMint_whenOwner(address to, uint256 amount) public {
        vm.assume(to != address(0));

        vm.prank(owner);
        usdm.mint(to, amount);

        assertEq(usdm.totalSupply(), amount);
        assertEq(usdm.balanceOf(to), amount);
    }

    function testFuzz_shouldEmit_Mint(address to, uint256 amount) public {
        vm.assume(to != address(0));

        vm.expectEmit();
        emit IUSDM.Mint(to, amount);

        vm.prank(owner);
        usdm.mint(to, amount);
    }

    function testFuzz_shouldRevert_whenNotOwner(address notOwner) public {
        vm.assume(notOwner != owner && notOwner != address(0));

        vm.prank(notOwner);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, notOwner));
        usdm.mint(makeAddr("to"), 1);
    }

    function test_shouldRevert_whenToZero() public {
        vm.prank(owner);
        vm.expectRevert(abi.encodeWithSelector(IERC20Errors.ERC20InvalidReceiver.selector, address(0)));
        usdm.mint(address(0), 1);
    }

}

contract USDM_Burn_Test is USDMTest {

    address from = makeAddr("from");
    uint256 initialBalance = 100 ether;

    function setUp() public override {
        super.setUp();

        vm.prank(owner);
        usdm.mint(from, initialBalance);
    }


    function testFuzz_shouldBurn_whenOwner(uint256 amount) public {
        amount = bound(amount, 0, initialBalance);

        vm.prank(owner);
        usdm.burn(from, amount);

        assertEq(usdm.totalSupply(), initialBalance - amount);
        assertEq(usdm.balanceOf(from), initialBalance - amount);
    }

    function testFuzz_shouldEmit_Burn(uint256 amount) public {
        amount = bound(amount, 0, initialBalance);

        vm.expectEmit();
        emit IUSDM.Burn(from, amount);

        vm.prank(owner);
        usdm.burn(from, amount);
    }

    function testFuzz_shouldRevert_whenNotOwner(address notOwner) public {
        vm.assume(notOwner != owner && notOwner != address(0));

        vm.prank(notOwner);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, notOwner));
        usdm.burn(from, 1);
    }

    function test_shouldRevert_whenFromZero() public {
        vm.prank(owner);
        vm.expectRevert(abi.encodeWithSelector(IERC20Errors.ERC20InvalidSender.selector, address(0)));
        usdm.burn(address(0), 1);
    }

    function testFuzz_shouldRevert_whenInsufficientBalance(uint256 amount) public {
        amount = bound(amount, initialBalance + 1, type(uint256).max);

        vm.prank(owner);
        vm.expectRevert(
            abi.encodeWithSelector(IERC20Errors.ERC20InsufficientBalance.selector, from, initialBalance, amount)
        );
        usdm.burn(from, amount);
    }

}

contract USDM_RenounceOwnership_Test is USDMTest {

    function test_shouldRevert_whenRenounceOwnership_whenOwner() public {
        vm.prank(owner);
        vm.expectRevert(USDM.RenounceOwnershipDisabled.selector);
        usdm.renounceOwnership();
    }

    function testFuzz_shouldRevert_whenRenounceOwnership_whenNotOwner(address notOwner) public {
        vm.assume(notOwner != owner);

        vm.prank(notOwner);
        vm.expectRevert(USDM.RenounceOwnershipDisabled.selector);
        usdm.renounceOwnership();
    }

}

contract USDM_Vault_Test is USDMTest {

    function _mockVault(address asset, address vault) internal {
        vm.mockCall(
            owner,
            abi.encodeWithSelector(IController.vault.selector, asset),
            abi.encode(vault)
        );
    }


    function setUp() public override {
        super.setUp();

        // Default mock to return zero address for any asset
        vm.mockCall(owner, abi.encodeWithSelector(IController.vault.selector), abi.encode(address(0)));
    }


    function testFuzz_shouldReturnZeroAddress_whenNoVaultSet(address asset) public view {
        assertEq(usdm.vault(asset), address(0));
    }

    function testFuzz_shouldReturnVault(address asset, address vault) public {
        vm.assume(asset != address(0));
        vm.assume(vault != address(0));

        _mockVault(asset, vault);

        vm.expectCall(owner, abi.encodeWithSelector(IController.vault.selector, asset));

        assertEq(usdm.vault(asset), vault);
    }

}

contract USDM_SupportsInterface_Test is USDMTest {

    bytes4 constant INTERFACE_ID_ERC165 = 0x01ffc9a7;
    bytes4 constant INTERFACE_ID_ERC20 = 0x36372b07;
    bytes4 constant INTERFACE_ID_ERC7575Share = 0xf815c03d;

    function test_shouldSupportIERC165() public view {
        assertTrue(usdm.supportsInterface(INTERFACE_ID_ERC165));
    }

    function test_shouldSupportIERC20() public view {
        assertTrue(usdm.supportsInterface(INTERFACE_ID_ERC20));
    }

    function test_shouldSupportIERC7575Share() public view {
        assertTrue(usdm.supportsInterface(INTERFACE_ID_ERC7575Share));
    }

    function testFuzz_shouldNotSupportRandomInterface(bytes4 interfaceId) public view {
        vm.assume(interfaceId != INTERFACE_ID_ERC165);
        vm.assume(interfaceId != INTERFACE_ID_ERC20);
        vm.assume(interfaceId != INTERFACE_ID_ERC7575Share);

        assertFalse(usdm.supportsInterface(interfaceId));
    }

}
