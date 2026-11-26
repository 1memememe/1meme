// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {MysteryBoxMod} from "../kit/mod_mysteryBox.sol";
import {KingOfHillMod} from "../kit/mod_kingOfHill.sol";
import {RouletteMod} from "../kit/mod_roulette.sol";
import {DecayDividendMod} from "../kit/mod_decayDividend.sol";
import {ReferralTreeMod} from "../kit/mod_referralTree.sol";
import {HolidayEggMod} from "../kit/mod_holidayEgg.sol";

contract MockRefToken {
    mapping(address => address) public referrer;
    function setRef(address who, address ref) external { referrer[who] = ref; }
}

contract NewMods16Test is Test {
    MockRefToken rt;
    address token;
    address alice = address(0xA11CE);
    address bob = address(0xB0B);
    address carol = address(0xC0FFEE);

    function setUp() public {
        rt = new MockRefToken();
        token = address(rt);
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
    function grad(address m) internal {
        vm.prank(token);
        (bool ok,) = m.call(abi.encodeWithSignature("onGraduated(address,uint256)", address(0), 0)); require(ok);
    }

    function test_mysteryBox() public {
        address m = proxy(address(new MysteryBoxMod()), "");
        buy(m, alice, 1, 0);
        buy(m, bob, 1, 0);
        buy(m, carol, 1, 0);
        tax(m, 1 ether);
        uint256 a0 = alice.balance;
        uint256 b0 = bob.balance;
        uint256 c0 = carol.balance;
        grad(m);
        uint256 delta = (alice.balance - a0) + (bob.balance - b0) + (carol.balance - c0);
        assertEq(delta, 1 ether, "three prizes sum to pot");
    }

    function test_kingOfHill() public {
        address m = proxy(address(new KingOfHillMod()), "");
        buy(m, alice, 1, 0);
        buy(m, bob, 1, 0);      // bob 登顶
        tax(m, 0.3 ether);
        uint256 before = bob.balance;
        grad(m);
        assertEq(bob.balance - before, 0.3 ether, "last king wins");
    }

    function test_roulette() public {
        address m = proxy(address(new RouletteMod()), abi.encode(uint256(5)));
        buy(m, alice, 100, 5);   // 5 % 37 == 5
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "roulette hit");
    }

    function test_decayDividend() public {
        address m = proxy(address(new DecayDividendMod()), abi.encode(uint256(1))); // 1 天半衰
        buy(m, alice, 100, 0);
        vm.warp(block.timestamp + 3 days);
        buy(m, bob, 100, 0);
        tax(m, 0.4 ether);
        DecayDividendMod dd = DecayDividendMod(payable(m));
        // 实时版：alice 权重已衰减为 100>>3=12，bob=100 → alice 少分
        assertTrue(dd.claimable(alice) < dd.claimable(bob), "early holder decayed below fresh");
    }

    function test_referralTree() public {
        address m = proxy(address(new ReferralTreeMod()), "");
        rt.setRef(alice, bob);        // alice 的一级推荐人是 bob
        rt.setRef(bob, carol);        // bob 的推荐人是 carol → carol 是 alice 的二级
        buy(m, alice, 100, 0.1 ether);
        tax(m, 0.4 ether);
        grad(m);
        ReferralTreeMod rf = ReferralTreeMod(payable(m));
        assertEq(rf.pending(bob), 0.4 ether * 7 / 10, "l1 gets 70%");
        assertEq(rf.pending(carol), 0.4 ether * 3 / 10, "l2 gets 30%");
    }

    function test_holidayEgg() public {
        address m = proxy(address(new HolidayEggMod()), abi.encode(uint256(1), uint256(1))); // 元旦
        vm.warp(0);   // 1970-01-01
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "holiday egg");
    }
}
