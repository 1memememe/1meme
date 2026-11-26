// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {SummerCoolMod} from "../kit/mod_summerCool.sol";
import {AutumnGoldMod} from "../kit/mod_autumnGold.sol";
import {WinterSnowMod} from "../kit/mod_winterSnow.sol";
import {PriceLadder5Mod} from "../kit/mod_priceLadder5.sol";
import {Rainbow7Mod} from "../kit/mod_rainbow7.sol";
import {DoubleMatchMod} from "../kit/mod_doubleMatch.sol";

contract MockPriceToken30 {
    uint256 public price_;
    constructor(uint256 p) { price_ = p; }
    function price() external view returns (uint256) { return price_; }
    function setPrice(uint256 p) external { price_ = p; }
}

contract NewMods30Test is Test {
    MockPriceToken30 tk;
    address token;
    address alice = address(0xA11CE);

    function setUp() public {
        tk = new MockPriceToken30(100);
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

    function test_summerCool() public {
        address m = proxy(address(new SummerCoolMod()), "");
        vm.warp(152 * 86400);   // 1970-06-01 附近（152 天 = 6 月 1 日）
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "summer");
    }

    function test_autumnGold() public {
        address m = proxy(address(new AutumnGoldMod()), "");
        vm.warp(244 * 86400);   // 9 月初
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "autumn");
    }

    function test_winterSnow() public {
        address m = proxy(address(new WinterSnowMod()), "");
        vm.warp(10 * 86400);   // 1970-01-11（1 月，冬季跨年区间）
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "winter");
    }

    function test_priceLadder5() public {
        address m = proxy(address(new PriceLadder5Mod()), "");
        tax(m, 1 ether);
        tk.setPrice(121);   // 突破 +20%
        uint256 before = alice.balance;
        buy(m, alice, 100, 0);
        assertEq(alice.balance - before, 0.2 ether, "ladder 20% of pot");
    }

    function test_rainbow7() public {
        address m = proxy(address(new Rainbow7Mod()), "");
        for (uint256 i = 0; i < 6; i++) buy(m, alice, 1, 100 + i);   // 末位 0-5
        buy(m, alice, 1, 106);   // 末位 6 → 集齐 7 个
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "rainbow");
    }

    function test_doubleMatch() public {
        address m = proxy(address(new DoubleMatchMod()), abi.encode(uint256(7), uint256(0)));
        vm.roll(100);   // 区块末位 0
        buy(m, alice, 100, 107);   // 金额末位 7
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "double match");
    }
}
