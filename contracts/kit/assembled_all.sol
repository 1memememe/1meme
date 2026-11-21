// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
// 自动生成（示例，供测试）
import {KernelBase} from "./KernelBase.sol";
import {HolderRankMod} from "./mod_holderRank.sol";
import {DividendMod} from "./mod_dividend.sol";
import {ModProxy} from "./ModProxy.sol";
import {JackpotMod} from "./mod_jackpot.sol";
import {MilestoneMod} from "./mod_milestone.sol";

contract AssembledToken is KernelBase {
    constructor(string memory n, string memory s, string memory mt, address cr, address pf, address rt, P memory p)
        KernelBase(n, s, mt, cr, pf, rt, p, _build()) {
        n; s; mt; cr; pf; rt; p;
    }

    function _build() internal returns (address[] memory mods) {
        mods = new address[](4);
        mods[0] = address(new ModProxy(address(new HolderRankMod()), address(this), ""));
        mods[1] = address(new ModProxy(address(new DividendMod()), address(this), ""));
        mods[2] = address(new ModProxy(address(new JackpotMod()), address(this), abi.encode(uint256(0))));
        mods[3] = address(new ModProxy(address(new MilestoneMod()), address(this), abi.encode(uint256(0))));
    }
}
