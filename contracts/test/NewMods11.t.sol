// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {PumpSignalMod} from "../kit/mod_pumpSignal.sol";
import {DumpSignalMod} from "../kit/mod_dumpSignal.sol";
import {LuckyWeekdayMod} from "../kit/mod_luckyWeekday.sol";
import {HourGlassMod} from "../kit/mod_hourGlass.sol";
import {JumpMilestoneMod} from "../kit/mod_jumpMilestone.sol";
import {WhaleGuardMod} from "../kit/mod_whaleGuard.sol";

contract MockToken11 {
    uint256 public price_;
    uint256 public realQuote_;
    constructor(uint256 p) { price_ = p; }
    function price() external view returns (uint256) { return price_; }
    function realQuote() external view returns (uint256) { return realQuote_; }
    function setPrice(uint256 p) external { price_ = p; }
    function setQuote(uint256 q) external { realQuote_ = q; }
}

contract NewMods11Test is Test {
    MockToken11 tk;
    address token;
    address alice = address(0xA11CE);
    address bob = address(0xB0B);

    function setUp() public {
        tk = new MockToken11(6250000000);
        token = address(tk);
        vm.deal(token, 10 ether);
        vm.deal(address(this), 10 ether);
    }

    function proxy(address impl, bytes memory data) internal returns (address) {
        return address(new ModProxy(impl, token, data));
    }
    function buy(address m, address who, uint256 toks, uint256 paid) internal {
        vm.prank(token);
        (bool ok,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", who, toks, paid)); require(ok);
    }
    function sell(address m, address who, uint256 toks, uint256 got) internal {
        vm.prank(token);
        (bool ok,) = m.call(abi.encodeWithSignature("onSell(address,uint256,uint256)", who, toks, got)); require(ok);
    }
    function tax(address m, uint256 v) internal {
        vm.prank(token);
        (bool ok,) = m.call{value: v}(abi.encodeWithSignature("onTax(uint256)", v)); require(ok);
    }

    function test_pumpSignal() public {
        address m = proxy(address(new PumpSignalMod()), abi.encode(uint256(1000))); // 10%
        buy(m, alice, 100, 0);          // lastPrice = 6.25e9
        tk.setPrice(7000000000);        // +12%
        buy(m, bob, 100, 0);
        uint256 before = bob.balance;
        tax(m, 0.2 ether);
        assertEq(bob.balance - before, 0.2 ether, "pump signal");
    }

    function test_dumpSignal() public {
        address m = proxy(address(new DumpSignalMod()), abi.encode(uint256(1000)));
        buy(m, alice, 100, 0);          // lastPrice = 6.25e9
        tk.setPrice(5000000000);        // -20%
        sell(m, alice, 50, 0);          // 砸盘 → armed
        buy(m, bob, 100, 0);            // 下一笔买家
        uint256 before = bob.balance;
        tax(m, 0.2 ether);
        assertEq(bob.balance - before, 0.2 ether, "dump signal");
    }

    function test_luckyWeekday() public {
        address m = proxy(address(new LuckyWeekdayMod()), abi.encode(uint256(5))); // 周五
        vm.warp(1 * 86400);   // 1970-01-02 = 周五
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "friday refund");
    }

    function test_hourGlass() public {
        address m = proxy(address(new HourGlassMod()), abi.encode(uint256(6)));
        tax(m, 0.2 ether);
        vm.warp(block.timestamp + 7 hours);
        uint256 before = alice.balance;
        buy(m, alice, 100, 0);   // 每 6 小时第一笔
        assertEq(alice.balance - before, 0.2 ether, "hour glass");
    }

    function test_jumpMilestone() public {
        address m = proxy(address(new JumpMilestoneMod()), abi.encode(uint256(1 ether)));
        tk.setQuote(2.5 ether);   // 从 0 跳到 2 档
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "jump milestone");
    }

    function test_whaleGuard() public {
        address m = proxy(address(new WhaleGuardMod()), abi.encode(uint256(1 ether), uint256(0.01 ether)));
        buy(m, bob, 100, 1 ether);      // 鲸鱼
        buy(m, alice, 100, 0.005 ether); // 小额散户
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "whale guard to small buyer");
    }
}
