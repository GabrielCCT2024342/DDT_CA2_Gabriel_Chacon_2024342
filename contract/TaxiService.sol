//SPDX-License-Identifier: MIT
pragma solidity ^0.8.34;

contract TaxiService{

    struct ride{
        uint256 rideID;
        address payable rider;
        address payable driver;
        uint256 fare;
        string status;
        bool riderIDConfirmed;
        bool driverIDConfirmed;
    }

    mapping(uint256 => ride) public rides;

    uint256 public nextRideID;
}
