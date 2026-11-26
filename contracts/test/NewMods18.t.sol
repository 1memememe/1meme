// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {LuckyWalletMod} from "../kit/mod_luckyWallet.sol";
import {FlashCrashMod} from "../kit/mod_flashCrash.sol";
import {TopHolderGuardMod} from "../kit/mod_topHolderGuard.sol";
import {DiamondWeightMod} from "../kit/mod_diamondWeight.sol";
import {ZigZagMod} from "../kit/mod_zigZag.sol";
import {ConsolationMod} from "../kit/mod_consolation.sol";

contract MockPriceToken18 {
    uint256 public price_;
    constructor(uint256 p) { price_ = p; }
    function price() external view returns (uint256) { return price_; }
    function setPrice(uint256 p) external { price_ = p; }
}

contract NewMods18Test is Test {
    MockPriceToken18 tk;
    address token;
    address alice = address(0xA11CE);
    address bob = address(0xB0B);
    address carol = address(0xC0FFEE);

    function setUp() public {
        tk = new MockPriceToken18(6250000000);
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
    function grad(address m) internal {
        vm.prank(token);
        (bool ok,) = m.call(abi.encodeWithSignature("onGraduated(address,uint256)", address(0), 0)); require(ok);
    }

    function test_luckyWallet() public {
        uint256 code = uint256(uint160(alice)) & 0xFFFF;
        address m = proxy(address(new LuckyWalletMod()), abi.encode(code));
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "wallet code hit");
    }

    function test_flashCrash() public {
        address m = proxy(address(new FlashCrashMod()), abi.encode(uint256(2000))); // 20%
        buy(m, alice, 100, 0);       // lastPrice=6.25e9
        tk.setPrice(5000000000);     // -20%
        sell(m, alice, 50, 0);       // 闪崩 → armed
        buy(m, bob, 100, 0);         // 下一买家
        uint256 before = bob.balance;
        tax(m, 0.2 ether);
        assertEq(bob.balance - before, 0.2 ether, "flash crash");
    }

    function test_topHolderGuard() public {
        address m = proxy(address(new TopHolderGuardMod()), "");
        buy(m, alice, 100, 0);
        buy(m, bob, 300, 0);
        buy(m, carol, 200, 0);
        tax(m, 1 ether);
        uint256 a0 = alice.balance;
        uint256 b0 = bob.balance;
        uint256 c0 = carol.balance;
        grad(m);
        assertEq(bob.balance - b0, 0.5 ether, "top1 50%");
        assertEq(carol.balance - c0, 0.3 ether, "top2 30%");
        assertEq(alice.balance - a0, 0.2 ether, "top3 20%");
    }

    function test_diamondWeight() public {
        address m = proxy(address(new DiamondWeightMod()), "");
        buy(m, alice, 100, 0);
        vm.warp(block.timestamp + 10 days);
        buy(m, bob, 100, 0);   // 后进，持有时间短
        tax(m, 0.4 ether);
        grad(m);
        DiamondWeightMod dw = DiamondWeightMod(payable(m));
        assertTrue(dw.pending(alice) > dw.pending(bob), "early holder weighted higher");
    }

    function test_zigZag() public {
        address m = proxy(address(new ZigZagMod()), abi.encode(uint256(4)));
        buy(m, alice, 1, 0); tk.setPrice(6300000000);
        buy(m, alice, 1, 0); tk.setPrice(6200000000);
        buy(m, alice, 1, 0); tk.setPrice(6400000000);
        buy(m, bob, 1, 0);   // 涨跌涨跌交替 4 笔
        uint256 before = bob.balance;
        tax(m, 0.2 ether);
        assertEq(bob.balance - before, 0.2 ether, "zigzag");
    }

    function test_consolation() public {
        address m = proxy(address(new ConsolationMod()), "");
        buy(m, alice, 100, 0);
        sell(m, alice, 50, 0);   // alice 卖过 → 进安慰名单
        tax(m, 1 ether);
        uint256 before = alice.balance;
        grad(m);
        assertEq(alice.balance - before, 0.1 ether, "consolation 10%");
    }
}
