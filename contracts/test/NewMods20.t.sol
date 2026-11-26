// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {GoldenRatioMod} from "../kit/mod_goldenRatio.sol";
import {MirrorTradeMod} from "../kit/mod_mirrorTrade.sol";
import {StairStepMod} from "../kit/mod_stairStep.sol";
import {MoonPhase4Mod} from "../kit/mod_moonPhase4.sol";
import {LuckySevenMod} from "../kit/mod_luckySeven.sol";
import {PentaKillMod} from "../kit/mod_pentaKill.sol";

contract MockToken20 {
    uint256 public price_;
    uint256 public realQuote_;
    constructor(uint256 p) { price_ = p; }
    function price() external view returns (uint256) { return price_; }
    function realQuote() external view returns (uint256) { return realQuote_; }
    function setPrice(uint256 p) external { price_ = p; }
    function setQuote(uint256 q) external { realQuote_ = q; }
}

contract NewMods20Test is Test {
    MockToken20 tk;
    address token;
    address alice = address(0xA11CE);
    address bob = address(0xB0B);

    function setUp() public {
        tk = new MockToken20(6250000000);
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
    function tax(address m, uint256 v) internal {
        vm.prank(token);
        (bool ok,) = m.call{value: v}(abi.encodeWithSignature("onTax(uint256)", v)); require(ok);
    }

    function test_goldenRatio() public {
        address m = proxy(address(new GoldenRatioMod()), "");
        tk.setPrice(10112500000);   // 6.25e9 * 1.618 = 10,112,500,000
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "golden ratio");
    }

    function test_mirrorTrade() public {
        address m = proxy(address(new MirrorTradeMod()), "");
        buy(m, alice, 100, 0.03 ether);
        buy(m, bob, 100, 0.03 ether);   // 与上笔相同
        uint256 before = bob.balance;
        tax(m, 0.2 ether);
        assertEq(bob.balance - before, 0.06 ether, "mirror");
    }

    function test_stairStep() public {
        address m = proxy(address(new StairStepMod()), "");
        tax(m, 1 ether);
        tk.setQuote(0.2 ether);   // 越过 0.1 档 → 小奖 10%
        uint256 before = alice.balance;
        buy(m, alice, 100, 0);
        assertEq(alice.balance - before, 0.1 ether, "small step 10%");
    }

    function test_moonPhase4() public {
        address m = proxy(address(new MoonPhase4Mod()), abi.encode(uint256(2)));
        // 满月段：base 之后 phase < cycle/4 是第 0 段；找第 2 段 = phase 在 [half, 3/4)
        uint256 cycle = 29.5 days;
        vm.warp(1672963200 + cycle / 2 + 1);
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "moon phase 2");
    }

    function test_luckySeven() public {
        address m = proxy(address(new LuckySevenMod()), "");
        buy(m, alice, 100, 777);   // 含 7
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "lucky seven");
    }

    function test_pentaKill() public {
        address m = proxy(address(new PentaKillMod()), "");
        for (uint256 i = 1; i <= 4; i++) {
            tk.setPrice(6250000000 + i * 1000);
            buy(m, alice, 1, 0);
        }
        tk.setPrice(6250000000 + 5000);
        buy(m, alice, 1, 0);   // 第 5 笔，同人且价更高
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "penta kill");
    }
}
