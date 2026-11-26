// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {PriceLadderMod} from "../kit/mod_priceLadder.sol";

contract MockPriced {
    uint256 public price_;
    constructor(uint256 p) { price_ = p; }
    function price() external view returns (uint256) { return price_; }
    function setPrice(uint256 p) external { price_ = p; }
}

contract PriceLadderModTest is Test {
    address token;
    address alice = address(0xA11CE);
    MockPriced mp;

    function modPL(bytes memory data) internal returns (PriceLadderMod) {
        return PriceLadderMod(payable(address(new ModProxy(address(new PriceLadderMod()), token, data))));
    }

    function setUp() public {
        mp = new MockPriced(6250000000);          // 初始价 6.25e-9
        token = address(mp);
        vm.deal(token, 10 ether);
    }

    function test_belowThresholdAccumulates() public {
        PriceLadderMod m = modPL(abi.encode(uint256(10000)));   // 涨一倍触发 → 12.5e-9
        vm.prank(token); m.onBuy(alice, 1, 0);                 // 价格还是初始 → 不触发
        vm.prank(token); m.onTax{value: 0.1 ether}(0.1 ether);
        assertEq(m.triggered(), false, "not triggered");
        assertEq(m.pot(), 0.1 ether, "pot");
    }

    function test_triggerPaysWinner() public {
        PriceLadderMod m = modPL(abi.encode(uint256(10000)));
        mp.setPrice(12500000000);                             // 达到 2 倍
        vm.prank(token); m.onBuy(alice, 1, 0);
        assertEq(m.triggered(), true, "triggered");
        vm.prank(token); m.onTax{value: 0.2 ether}(0.2 ether);
        assertEq(m.paidOut(), true, "paid");
        assertEq(m.pot(), 0, "pot zero");
        assertEq(m.pendingWinner(), alice, "winner");
    }

    function test_hooksOnlyToken() public {
        PriceLadderMod m = modPL(abi.encode(uint256(10000)));
        vm.prank(address(0xB0B));
        vm.expectRevert(bytes("only token"));
        m.onBuy(alice, 1, 0);
    }

        function test_onlyOnce() public {
        PriceLadderMod m = modPL(abi.encode(uint256(10000)));
        mp.setPrice(12500000000);
        vm.prank(token); m.onBuy(alice, 1, 0);
        vm.prank(token); m.onTax{value: 0.2 ether}(0.2 ether);
        // 第二次买入不会再次触发
        vm.prank(token); m.onBuy(alice, 1, 0);
        vm.prank(token); m.onTax{value: 0.1 ether}(0.1 ether);
        assertEq(m.paidOut(), true, "still one");
        assertEq(m.pot(), 0.1 ether, "accrue after");
    }
}
