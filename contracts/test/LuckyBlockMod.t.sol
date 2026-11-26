// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {LuckyBlockMod} from "../kit/mod_luckyBlock.sol";

contract LuckyBlockModTest is Test {
    address token = address(0x700E1);
    address alice = address(0xA11CE);

    function modLB(bytes memory data) internal returns (LuckyBlockMod) {
        return LuckyBlockMod(payable(address(new ModProxy(address(new LuckyBlockMod()), token, data))));
    }

    function setUp() public {
        vm.deal(token, 10 ether);
    }

    function test_noWinAccumulates() public {
        LuckyBlockMod m = modLB(abi.encode(uint256(100)));
        vm.roll(101);                       // 101 % 100 != 0 → 不中奖
        vm.prank(token); m.onBuy(alice, 1, 0);
        vm.prank(token); m.onTax{value: 0.1 ether}(0.1 ether);
        assertEq(m.pot(), 0.1 ether, "pot");
        assertEq(m.totalWins(), 0, "wins");
    }

    function test_winRefundsPot() public {
        LuckyBlockMod m = modLB(abi.encode(uint256(100)));
        vm.roll(99);                        // 先积累
        vm.prank(token); m.onBuy(alice, 1, 0);
        vm.prank(token); m.onTax{value: 0.1 ether}(0.1 ether);

        vm.roll(200);                       // 200 % 100 == 0 → 中奖
        vm.prank(token); m.onBuy(alice, 1, 0);
        vm.prank(token); m.onTax{value: 0.05 ether}(0.05 ether);

        assertEq(m.pot(), 0, "pot zero");
        assertEq(m.totalWins(), 1, "one win");
        assertEq(m.lastBuyer(), alice, "buyer");
    }

    function test_hooksOnlyToken() public {
        LuckyBlockMod m = modLB(abi.encode(uint256(100)));
        vm.prank(address(0xB0B));
        vm.expectRevert(bytes("only token"));
        m.onBuy(address(0xB0B), 1, 0);
    }

        function test_refusingBuyerKeepsPot() public {
        RejectorR r = new RejectorR();
        LuckyBlockMod m = modLB(abi.encode(uint256(100)));
        vm.roll(200);
        vm.prank(token); m.onBuy(address(r), 1, 0);
        vm.prank(token); m.onTax{value: 0.2 ether}(0.2 ether);
        assertEq(m.pot(), 0.2 ether, "kept");
        assertEq(m.totalWins(), 0, "no win");
    }
}

contract RejectorR { }
