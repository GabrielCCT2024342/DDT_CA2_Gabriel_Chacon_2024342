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

    function requestRide() external payable returns(uint256){
        require(msg.value > 0, "Fare must be more than 0");

        uint rideID = nextRideID;

        rides[rideID] = ride({
            rideID: rideID,
            rider: payable(msg.sender),
            driver: payable(address(0)),
            fare: msg.value,
            status: "Pending",
            riderIDConfirmed: false,
            driverIDConfirmed: false
        });

        nextRideID++;

        return rideID;
    }
}
