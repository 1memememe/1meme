// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {HexEMod} from "../kit/mod_hexE.sol";
import {OneMemeMod} from "../kit/mod_oneMeme.sol";

contract NewMods49Test is Test {
    address token = address(0x700E1);
    address alice = address(0xA11CE);

    function setUp() public {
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

    function test_hexE() public {
        address m = proxy(address(new HexEMod()), "");
        buy(m, alice, 100, 0x1E);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "hex E");
    }

    function test_oneMeme() public {
        address m = proxy(address(new OneMemeMod()), "");
        buy(m, alice, 100, 1111);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "one meme");
    }
}
