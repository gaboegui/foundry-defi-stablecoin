// SPDX-License-Identifier: MIT
pragma solidity ^0.8.27;

import { ERC20Burnable, ERC20 } from "@openzeppelin/contracts/token/ERC20/extensions/ERC20Burnable.sol";
import { Ownable } from "@openzeppelin/contracts/access/Ownable.sol";

/**
 * @title DescentralizedStableCoin 
 * @author Gabriel Eguiguren P.
 * @notice This is the contract meant to be governed by DSCEngine -> (Ownable). This contract is just ERC20
 * implementation of our StableCoin system.
 * 
 * Relative Stability: Anchored or Pegged →> $1.00
 * Stability Mechanism (Minting): Algorithmic (Decentralized)
 * Collateral: Exogenous (Crypto)  (wETH & wBTC)
 */
contract DescentralizedStableCoin is ERC20Burnable, Ownable {
    
    error DescentralizedStableCoin__AmountMustBeMoreThanZero();
    error DescentralizedStableCoin__BurnAmountMustBeLessThanBalance();
    error DescentralizedStableCoin__NotMintToZeroAddress();
    
    constructor() 
        ERC20("GaBo USD Decentralized SC", "G-USDC") 
        Ownable(msg.sender){}

    /**
     * Only DSCEngine can burn tokens (onlyOwner)
     */
    function burn (uint256 _amount) public override onlyOwner {
        uint256 balance = balanceOf(msg.sender);
        if (_amount <= 0){
            revert DescentralizedStableCoin__AmountMustBeMoreThanZero();
        }
        if (_amount > balance){
            revert DescentralizedStableCoin__BurnAmountMustBeLessThanBalance();
        }
        super.burn(_amount);
    }

    function mint(address _to, uint256 _amount) external onlyOwner returns(bool) {
        if (_to == address(0)){
            revert DescentralizedStableCoin__NotMintToZeroAddress();
        }
         if (_amount <= 0){
            revert DescentralizedStableCoin__AmountMustBeMoreThanZero();
        }

        _mint(_to, _amount);
        return true;
    }
}