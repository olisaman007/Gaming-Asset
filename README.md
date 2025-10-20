# Gaming Asset Marketplace - In-Game Item Trading

A decentralized smart contract for trading gaming assets with player reputation tracking and secure escrow management.

## Features

- **Asset Listing**: Players can list gaming items for sale
- **Direct Purchase**: Other players can buy assets at listed prices
- **Bidding System**: Players can place time-limited bids with escrow
- **Player Stats**: Track trading history and reputation
- **Platform Fees**: Configurable marketplace fees (0-10%)
- **Escrow Protection**: Secure fund handling for all transactions

## Contract Functions

### Public Functions

- `list-game-asset`: Add asset to marketplace
- `purchase-game-asset`: Buy asset at listed price
- `place-player-bid`: Submit time-limited bid
- `accept-player-bid`: Accept player's bid
- `unlist-game-asset`: Remove asset from listing
- `reclaim-expired-player-bid`: Retrieve expired bid funds
- `update-platform-fee`: Admin fee adjustment

### Read-Only Functions

- `get-game-asset`: Retrieve asset details
- `get-player-bid`: Check bid information
- `get-player-stats`: View player statistics
- `get-platform-fee`: Current fee percentage
- `get-platform-volume`: Total transaction volume
- `calculate-platform-fee`: Preview fee split

## Security Features

- Comprehensive input validation
- Ownership verification
- Self-trade prevention
- Escrow-based fund protection
- Expiration-based bid management
- Admin-only configuration

## Error Codes

- `3001`: Forbidden access
- `3002`: Asset not found
- `3003`: Duplicate asset
- `3004`: Low balance
- `3005`: Price invalid
- `3006`: Self-trade blocked
- `3007`: Holder mismatch
- `3008`: Parameter invalid
- `3009`: Bid expired
- `3010`: Bid inactive
