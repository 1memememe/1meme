// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {LuckyAMod} from "../kit/mod_luckyA.sol";
import {TripleDigitMod} from "../kit/mod_tripleDigit.sol";
import {TwoPairsMod} from "../kit/mod_twoPairs.sol";
import {PrimeSumMod} from "../kit/mod_primeSum.sol";
import {PriceFallMod} from "../kit/mod_priceFall.sol";
import {Rainbow2Mod} from "../kit/mod_rainbow2.sol";

contract MockPriceToken35 {
    uint256 public price_;
    constructor(uint256 p) { price_ = p; }
    function price() external view returns (uint256) { return price_; }
    function setPrice(uint256 p) external { price_ = p; }
}

contract NewMods35Test is Test {
    MockPriceToken35 tk;
    address token;
    address alice = address(0xA11CE);

    function setUp() public {
        tk = new MockPriceToken35(100);   // 末位 0 → face1=0, face2=5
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

    function test_luckyA() public {
        address m = proxy(address(new LuckyAMod()), "");
        buy(m, alice, 100, 0x1A);   // hex 含 A
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "lucky A");
    }

    function test_tripleDigit() public {
        address m = proxy(address(new TripleDigitMod()), "");
        buy(m, alice, 100, 555);   // 末三位相同
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "triple digit");
    }

    function test_twoPairs() public {
        address m = proxy(address(new TwoPairsMod()), "");
        buy(m, alice, 100, 1122);   // 两对
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "two pairs");
    }

    function test_primeSum() public {
        address m = proxy(address(new PrimeSumMod()), "");
        vm.roll(1001);   // 数字和 2 是质数
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "prime sum");
    }

    function test_priceFall() public {
        address m = proxy(address(new PriceFallMod()), "");
        tk.setPrice(200);   // 高点
        buy(m, alice, 1, 0);
        tk.setPrice(150);   // 回落 25% 但仍 > 发行价 100
        buy(m, alice, 1, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "price fall");
    }

    function test_rainbow2() public {
        address m = proxy(address(new Rainbow2Mod()), "");
        buy(m, alice, 100, 105);   // 末位 5 = face2
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "rainbow2");
    }
}
