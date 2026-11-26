// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {PriceSevenMod} from "../kit/mod_priceSeven.sol";
import {OddEvenBuyerMod} from "../kit/mod_oddEvenBuyer.sol";
import {MonthPrimeMod} from "../kit/mod_monthPrime.sol";
import {FiveNineMod} from "../kit/mod_fiveNine.sol";
import {TripleTwoMod} from "../kit/mod_tripleTwo.sol";
import {PriceParityMod} from "../kit/mod_priceParity.sol";

contract MockPriceToken41 {
    uint256 public price_;
    constructor(uint256 p) { price_ = p; }
    function price() external view returns (uint256) { return price_; }
    function setPrice(uint256 p) external { price_ = p; }
}

contract NewMods41Test is Test {
    MockPriceToken41 tk;
    address token;
    address alice = address(0xA11CE);   // 偶数（659918）
    address oddAddr = address(0xB0B);   // 奇数（2827）

    function setUp() public {
        tk = new MockPriceToken41(114);   // 末两位 14 = 7 的倍数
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

    function test_priceSeven() public {
        address m = proxy(address(new PriceSevenMod()), "");
        buy(m, alice, 100, 0);   // price 114，末两位 14 %7==0
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "price seven");
    }

    function test_oddEvenBuyer() public {
        address m = proxy(address(new OddEvenBuyerMod()), "");
        buy(m, oddAddr, 1, 0);   // 奇地址
        buy(m, alice, 1, 0);     // 偶地址
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "odd-even buyer");
    }

    function test_monthPrime() public {
        address m = proxy(address(new MonthPrimeMod()), "");
        vm.warp(32 * 86400);   // 1970-02-02（2 月质数月）
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "prime month");
    }

    function test_fiveNine() public {
        address m = proxy(address(new FiveNineMod()), "");
        buy(m, alice, 100, 105);   // 末位 5
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "five nine");
    }

    function test_tripleTwo() public {
        address m = proxy(address(new TripleTwoMod()), "");
        buy(m, alice, 1, 1011);
        buy(m, alice, 1, 2011);
        buy(m, alice, 1, 3011);   // 末两位都 11
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "triple two");
    }

    function test_priceParity() public {
        address m = proxy(address(new PriceParityMod()), "");
        tk.setPrice(112);   // 末位 2
        vm.roll(102);       // 区块末位 2
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "price parity");
    }
}
