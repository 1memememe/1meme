// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {BlockLottoMod} from "../kit/mod_blockLotto.sol";
import {DailyJackpotMod} from "../kit/mod_dailyJackpot.sol";
import {LuckyHourMod} from "../kit/mod_luckyHour.sol";
import {MilestoneEggMod} from "../kit/mod_milestoneEgg.sol";
import {AirdropToolMod} from "../kit/mod_airdropTool.sol";
import {WheelSpinMod} from "../kit/mod_wheelSpin.sol";

contract MockQuoteToken {
    uint256 public realQuote_;
    constructor() {}
    function realQuote() external view returns (uint256) { return realQuote_; }
    function setQuote(uint256 q) external { realQuote_ = q; }
}

contract NewMods3Test is Test {
    address token;
    MockQuoteToken qt;
    address alice = address(0xA11CE);
    address bob = address(0xB0B);

    function setUp() public {
        qt = new MockQuoteToken();
        token = address(qt);
        vm.deal(token, 10 ether);
        vm.deal(address(this), 10 ether);
    }

    function proxy(address impl, bytes memory data) internal returns (address) {
        return address(new ModProxy(impl, token, data));
    }

    function test_blockLotto() public {
        address m = proxy(address(new BlockLottoMod()), abi.encode(uint256(1))); // 尾数 1
        vm.roll(101);   // 101 % 10 == 1 → 中奖
        vm.prank(token);
        (bool ok1,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", alice, 100, 0)); require(ok1);
        uint256 before = alice.balance;
        vm.prank(token);
        (bool ok2,) = m.call{value: 0.2 ether}(abi.encodeWithSignature("onTax(uint256)", uint256(0.2 ether))); require(ok2);
        assertEq(alice.balance - before, 0.2 ether, "lotto refund");
    }

    function test_dailyJackpot() public {
        address m = proxy(address(new DailyJackpotMod()), "");
        vm.prank(token);
        (bool ok1,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", alice, 100, 0)); require(ok1);
        vm.prank(token);
        (bool ok2,) = m.call{value: 0.3 ether}(abi.encodeWithSignature("onTax(uint256)", uint256(0.3 ether))); require(ok2);
        vm.warp(block.timestamp + 1 days);
        uint256 before = alice.balance;
        vm.prank(token);
        (bool ok3,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", bob, 100, 0)); require(ok3); // 跨天 → 发昨天
        assertEq(alice.balance - before, 0.3 ether, "yesterday's last buyer paid");
    }

    function test_luckyHour() public {
        address m = proxy(address(new LuckyHourMod()), abi.encode(uint256(12))); // 12 点
        vm.warp(12 * 3600);   // 12:00 UTC
        vm.prank(token);
        (bool ok1,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", alice, 100, 0)); require(ok1);
        uint256 before = alice.balance;
        vm.prank(token);
        (bool ok2,) = m.call{value: 0.2 ether}(abi.encodeWithSignature("onTax(uint256)", uint256(0.2 ether))); require(ok2);
        assertEq(alice.balance - before, 0.2 ether, "lucky hour refund");
    }

    function test_milestoneEgg() public {
        address m = proxy(address(new MilestoneEggMod()), abi.encode(uint256(1 ether)));
        qt.setQuote(1.1 ether);   // 越过 1 BNB 档
        vm.prank(token);
        (bool ok1,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", alice, 100, 0)); require(ok1);
        uint256 before = alice.balance;
        vm.prank(token);
        (bool ok2,) = m.call{value: 0.2 ether}(abi.encodeWithSignature("onTax(uint256)", uint256(0.2 ether))); require(ok2);
        assertEq(alice.balance - before, 0.2 ether, "milestone egg");
    }

    function test_airdropTool() public {
        address m = proxy(address(new AirdropToolMod()), abi.encode(uint256(10)));
        vm.prank(token);
        (bool ok1,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", alice, 100, 0)); require(ok1);
        vm.prank(token);
        (bool ok2,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", bob, 100, 0)); require(ok2);
        vm.prank(token);
        (bool ok3,) = m.call{value: 0.4 ether}(abi.encodeWithSignature("onTax(uint256)", uint256(0.4 ether))); require(ok3);
        uint256 before = alice.balance;
        vm.prank(token);
        (bool ok4,) = m.call(abi.encodeWithSignature("onGraduated(address,uint256)", address(0), 0)); require(ok4);
        assertEq(alice.balance - before, 0.2 ether, "airdrop 0.4/2");
    }

    function test_wheelSpinWeighted() public {
        address m = proxy(address(new WheelSpinMod()), "");
        vm.prank(token);
        (bool ok1,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", alice, 100, 0)); require(ok1);
        vm.prank(token);
        (bool ok2,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", alice, 100, 0)); require(ok2); // alice 2 票
        vm.prank(token);
        (bool ok3,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", bob, 100, 0)); require(ok3);   // bob 1 票
        vm.prank(token);
        (bool ok4,) = m.call{value: 0.3 ether}(abi.encodeWithSignature("onTax(uint256)", uint256(0.3 ether))); require(ok4);
        vm.prank(token);
        (bool ok5,) = m.call(abi.encodeWithSignature("onGraduated(address,uint256)", address(0), 0)); require(ok5);
        WheelSpinMod w = WheelSpinMod(payable(m));
        assertEq(w.prize(), 0.3 ether, "prize");
        assertTrue(w.winner() == alice || w.winner() == bob, "winner is a buyer");
    }
}
