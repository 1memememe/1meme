// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {HexA9Mod} from "../kit/mod_hexA9.sol";
import {PriceNineMod} from "../kit/mod_priceNine.sol";
import {BlockSevenMod} from "../kit/mod_blockSeven.sol";
import {MonthEightMod} from "../kit/mod_monthEight.sol";
import {DoubleNineMod} from "../kit/mod_doubleNine.sol";
import {TripleOneMod} from "../kit/mod_tripleOne.sol";

contract MockPriceToken45 {
    uint256 public price_;
    constructor(uint256 p) { price_ = p; }
    function price() external view returns (uint256) { return price_; }
    function setPrice(uint256 p) external { price_ = p; }
}

contract NewMods45Test is Test {
    MockPriceToken45 tk;
    address token;
    address alice = address(0xA11CE);

    function setUp() public {
        tk = new MockPriceToken45(100);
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

    function test_hexA9() public {
        address m = proxy(address(new HexA9Mod()), "");
        buy(m, alice, 100, 0x1A);   // hex 含 A
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "hex A9");
    }

    function test_priceNine() public {
        address m = proxy(address(new PriceNineMod()), "");
        tk.setPrice(109);
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "price nine");
    }

    function test_blockSeven() public {
        address m = proxy(address(new BlockSevenMod()), "");
        vm.roll(107);
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "block seven");
    }

    function test_monthEight() public {
        address m = proxy(address(new MonthEightMod()), "");
        vm.warp(212 * 86400);   // 1970-08-01
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "month eight");
    }

    function test_doubleNine() public {
        address m = proxy(address(new DoubleNineMod()), "");
        buy(m, alice, 100, 199);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "double nine");
    }

    function test_tripleOne() public {
        address m = proxy(address(new TripleOneMod()), "");
        buy(m, alice, 100, 111);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "triple one");
    }
}
