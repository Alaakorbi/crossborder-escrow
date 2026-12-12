// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.13;

contract Counter {
    uint256 public number;
    address public owner;

    constructor() {
        owner = msg.sender;
    }

    function setNumber(uint256 newNumber) public {
        require(msg.sender == owner, "Not owner");
        number = newNumber;
    }

    function increment() public {
        number++;
    }

    function decrement() public {
        number--;
    }

    //EX 5
    function deposit() public payable {
        //payable lets the function receive ETH
        require(msg.value > 0, "Send some ETH");
        //msg.value is the amount sent with the call
    }

    function balance() public view returns (uint256) {
        return address(this).balance;
        //view means the function only reads data and changes nothing
    }

    //EX 6
    function withdraw() public {
        require(msg.sender == owner, "Not owner");
        (bool ok,) = owner.call{value: address(this).balance}("");
        require(ok, "Transfer failed");
    }
}
