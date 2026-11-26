// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test} from "forge-std/Test.sol";
import {KitHelper} from "./KitHelper.sol";
import {AssembledToken} from "../kit/assembled_all.sol";
import {KernelBase} from "../kit/KernelBase.sol";
import {DividendMod} from "../kit/mod_dividend.sol";
import {HolderRankMod} from "../kit/mod_holderRank.sol";

contract KitAssembledTest is Test, KitHelper {
    AssembledToken token;
    address alice = address(0xA11CE);

    function setUp() public {
        vm.deal(alice, 100 ether);
        vm.deal(address(this), 100 ether);
        token = new AssembledToken("Asm", "ASM", "{}", address(this), address(0xBEEF),
            address(0x10ED43C718714eb63d5aA57B78B54704E256024E),
            P(300, 500, 15 ether, 4000, 0, 0, 0, 0, 0, 0, 0, 0, 0));
    }

    function test_modulesDeployed() public view { assertEq(token.modulesCount(), 4); }

    function test_tradeWorks() public {
        vm.prank(alice);
        uint256 out = token.buy{value: 1 ether}(0);
        assertGt(out, 0);
        vm.prank(alice);
        assertGt(token.sell(out / 2, 0), 0);
    }

    function test_dividendAccrues() public {
        vm.prank(alice);
        token.buy{value: 2 ether}(0);
        DividendMod div = DividendMod(payable(token.modules(1)));
        assertGt(div.pending(alice), 0, "no dividend");
        vm.prank(alice);
        div.claim();
        assertEq(div.pending(alice), 0);
    }

    function test_rankRecords() public {
        vm.prank(alice);
        token.buy{value: 1 ether}(0);
        assertEq(HolderRankMod(token.modules(0)).buys(alice), 1);
    }
}
