//SPDX-License-Identifier: MIT
pragma solidity ^0.8.34;

contract TaxiService{

    enum rideStatus{
        Pending,
        Accepted,
        InProgress,
        Completed,
        Cancelled
    }

    //used to store all data related to a ride
    struct Ride{
        //identifies a unique ride
        uint256 rideID;
        //address of the person requesting the ride
        address payable rider;
        //address of the person driving
        address payable driver;
        //amount being paid at the end of the ride (Decided by the app in the future)
        uint256 fare;
        //to keep track of the status of the ride
        rideStatus status;
        //both of these bool are used to confirm the identity of the parties involved
        bool riderIDConfirmed;
        bool driverIDConfirmed;
    }

    //stores all rides
    mapping(uint256 => Ride) public rides;

    //default starts at 0, used to assign ride ids
    uint256 public nextRideID;

    //used to prevent transaction being repeated multiple times
    bool private locked;

    //reentrancy attacks try to repeatedly trigger a function, in this case to drain money
    modifier antiReentrancy(){
        //checks that it is not locked
        require(!locked, "Transaction already in progress");
        //locks the transaction
        locked = true;
        //runs the function
        _;
        //unlocks the transaction
        locked = false;
    }

    //events added for better monitoring from the future app

    event rideRequested(
        uint256 indexed rideID,
        address indexed rider,
        uint256 fare
    );

    event rideAccepted(
        uint256 indexed rideID,
        address indexed driver
    );

    event IDConfirmed(
        uint256 indexed rideID,
        address indexed party
    );

    event rideStarted(
        uint256 indexed rideID
    );

    event rideCompleted(
        uint256 indexed rideID,
        address indexed rider,
        address indexed driver,
        uint256 fare
    );

    event rideCancelled(
        uint256 indexed rideID,
        address indexed rider,
        uint256 refund
    );

    //rider requests a ride and pays the fare
    function requestRide() external payable returns(uint256){
        //checks that the fare is bigger than 0
        require(msg.value > 0, "Fare must be more than 0");

        //used to uniquely identify the ride
        uint rideID = nextRideID;

        //creates a new ride object
        rides[rideID] = Ride({
            //uses the previously assigned id
            rideID: rideID,
            //the address of the user requesting the ride is saved as the rider
            rider: payable(msg.sender),
            //the driver address is set as 0x00000... for now as the driver hasn't accepted yet
            driver: payable(address(0)),
            //stores the price of the ride
            fare: msg.value,
            //sets the status as pending
            status: rideStatus.Pending,
            //sets both bools as false in preparation for the confirmation later
            riderIDConfirmed: false,
            driverIDConfirmed: false
        });

        //advances to the next ride id
        nextRideID++;

        //sends event
        emit rideRequested(rideID, msg.sender, msg.value);

        //used in the hypothetical app
        return rideID;
    }

    //driver accepts a ride waiting fo approval
    function acceptRide(uint256 rideID) external{
        //opens the ride associated to the rideID
        Ride storage ride = rides[rideID];

        //checks if the ride is waiting to be accepted
        require(ride.status == rideStatus.Pending, "Ride is not waiting to be accepted");
        //checks if the rider and driver have the same address
        require(msg.sender != ride.rider, "Rider cannot be the same as driver");
        
        //sets the driver address from the 0x000... to the one that accepted the ride
        ride.driver = payable(msg.sender);
        //updates the ride status
        ride.status = rideStatus.Accepted;

        //sends event
        emit rideAccepted(rideID, msg.sender);
    }

    //driver confirms identity of rider
    function confirmRiderID(uint256 rideID) external{
        //opens the ride associated to the rideID
        Ride storage ride = rides[rideID];

        //checks that the ride is awaiting confirmation
        require(ride.status == rideStatus.Accepted, "Ride is not awaiting identity confirmation");
        //checks that the person confirming the riders identity is the driver
        require(msg.sender == ride.driver, "Only driver can confirm rider identity");

        //sets the bool as true
        ride.riderIDConfirmed = true;

        //sends event
        emit IDConfirmed(rideID, msg.sender);

        //call the function to check if the other confirmation has been completed
        checkIDConfirmation(ride);
    }

    //rider confirms identity of driver
    function confirmDriverID(uint256 rideID) external{
        //opens the ride associated to the rideID
        Ride storage ride =rides[rideID];

        //checks that the ride is awaiting confirmation
        require(ride.status == rideStatus.Accepted, "Ride is not awaiting identity confirmation");
        //checks that the person confirming the drivers identity is the rider
        require(msg.sender == ride.rider, "Only rider can confirm driver identity");

        //sets the bool as true
        ride.driverIDConfirmed = true;

        //sends event
        emit IDConfirmed(rideID, msg.sender);

        //call the function to check if the other confirmation has been completed
        checkIDConfirmation(ride);
    }

    //checks that both parties have been confirmed to start the next step of the ride
    function checkIDConfirmation(Ride storage ride) private{
        //if both confirmations are true
        if(ride.driverIDConfirmed && ride.riderIDConfirmed){
            //set the ride status as in progress
            ride.status = rideStatus.InProgress;

            //sends event
            emit rideStarted(ride.rideID);
        }
    }

    //finishes the ride
    function completeRide(uint256 rideID) external antiReentrancy{
        //opens the ride associated to the rideID
        Ride storage ride = rides[rideID];

        //only the app that the driver uses can finish the ride
        //the plan would be for the app to automaically detect it has finished and call this function
        require(msg.sender == ride.driver, "Only driver side can complete ride");
        //checks that the ride is currently in progress
        require(ride.status == rideStatus.InProgress, "Ride is not in progress");

        //updates the status to completed
        ride.status = rideStatus.Completed;

        //variables used for readibility of later call
        uint256 payment = ride.fare;
        address payable driver = ride.driver;

        //only stores the result of the bool returned by call
        (bool success, ) = driver.call{value: payment}("");

        //used so that if payment fails a message is sent
        require(success, "Payment failed");

        //sends event
        emit rideCompleted(rideID, ride.rider, driver, payment);
    }

    //cancels the ride
    function cancelRide(uint256 rideID) external antiReentrancy{
        //opens the ride associated to the rideID
        Ride storage ride = rides[rideID];

        //checks that the rider is the one trying to cancel
        require(msg.sender == ride.rider, "Only rider can cancel ride");
        //checks that the ride hasn't moved past the pending stage
        require(ride.status == rideStatus.Pending, "Ride can no longer be cancelled");

        //sets the ride as cancelled
        ride.status = rideStatus.Cancelled;

        //variables used for readibility of later call
        uint256 refund = ride.fare;
        address payable rider = ride.rider;

        //only stores the result of the bool returned by call
        (bool success, ) = rider.call{value: refund}("");

        //used so that if payment fails a message is sent
        require(success, "Refund failed");

        //sends event
        emit rideCancelled(rideID, rider, refund);
    }

    //returns the status of a ride
    //to be used by the app to display for rider and driver
    function getRideStatus(uint256 rideID) external view returns (rideStatus){
        return rides[rideID].status;
    }
}
