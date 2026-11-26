// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {LuckySevenMod} from "../kit/mod_luckySeven.sol";
import {LuckySeven2Mod} from "../kit/mod_luckySeven2.sol";
import {PriceEightMod} from "../kit/mod_priceEight.sol";
import {HexCMod} from "../kit/mod_hexC.sol";
import {TripleEightMod} from "../kit/mod_tripleEight.sol";
import {MonthTenMod} from "../kit/mod_monthTen.sol";
import {SmoothSixEightMod} from "../kit/mod_smoothSixEight.sol";

contract MockPriceToken47 {
    uint256 public price_;
    constructor(uint256 p) { price_ = p; }
    function price() external view returns (uint256) { return price_; }
    function setPrice(uint256 p) external { price_ = p; }
}

contract NewMods47Test is Test {
    MockPriceToken47 tk;
    address token;
    address alice = address(0xA11CE);

    function setUp() public {
        tk = new MockPriceToken47(100);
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

    function test_luckySeven() public {
        address m = proxy(address(new LuckySeven2Mod()), "");
        buy(m, alice, 100, 177);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "lucky seven");
    }

    function test_luckySevenRestore() public {
        address m = proxy(address(new LuckySevenMod()), "");
        buy(m, alice, 100, 700);   // 能被 7 整除
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "lucky seven restore");
    }

    function test_priceEight() public {
        address m = proxy(address(new PriceEightMod()), "");
        tk.setPrice(108);
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "price eight");
    }

    function test_hexC() public {
        address m = proxy(address(new HexCMod()), "");
        buy(m, alice, 100, 0x1C);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "hex C");
    }

    function test_tripleEight() public {
        address m = proxy(address(new TripleEightMod()), "");
        buy(m, alice, 100, 888);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "triple eight");
    }

    function test_monthTen() public {
        address m = proxy(address(new MonthTenMod()), "");
        vm.warp(273 * 86400);   // 1970-10-01
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "month ten");
    }

    function test_smoothSixEight() public {
        address m = proxy(address(new SmoothSixEightMod()), "");
        buy(m, alice, 100, 168);   // 末两位 68
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "smooth 68");
    }
}
