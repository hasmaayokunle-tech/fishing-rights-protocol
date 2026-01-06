
A blockchain-based cooperative fishing rights management system that enables fair and transparent allocation of fishing zones and quotas through token-based permits.

## Overview

This protocol establishes a decentralized framework for managing fishing access rights. Fisherfolk obtain token-based permits that grant them permission to fish in specific zones with predetermined quotas. The system ensures sustainable resource management while providing transparent tracking of fishing activities.

## Core Functionality

### Zone Management
- Define fishing zones with geographic boundaries and species restrictions
- Set seasonal availability and maximum capacity per zone
- Track active permits and remaining capacity for each zone

### Permit System
- Issue token-based permits to registered fisherfolk
- Each permit specifies zone access, quota limits, and validity period
- Transfer permits between authorized parties
- Revoke permits when necessary

### Quota Tracking
- Monitor catch amounts against allocated quotas
- Real-time quota consumption tracking
- Automated enforcement of quota limits
- Historical catch data storage

### Cooperative Governance
- Register fishing cooperatives and member associations
- Cooperative-level quota allocation and distribution
- Member management and verification
- Democratic decision-making for resource allocation

## Technical Architecture

The smart contract maintains:
- Zone registry with capacity and rules
- Permit ledger with ownership and status
- Quota consumption records
- Cooperative membership database
- Administrative controls for zone and permit management

## Getting Started

### Prerequisites
- Clarinet CLI installed
- Node.js and npm

### Installation

```bash
npm install
```

### Check Contract Syntax

```bash
clarinet check
```

### Run Tests

```bash
npm test
```

## Usage Scenarios

1. **Zone Administrator** creates new fishing zones with capacity limits
2. **Cooperative Manager** requests permits for members
3. **Fisherfolk** receive permits granting zone access and quotas
4. **Fisherfolk** report catch data to update quota consumption
5. **Regulators** monitor compliance and resource sustainability

## Data Structures

- **Zones**: Location, species, capacity, season, status
- **Permits**: Owner, zone, quota, validity, activation status
- **Catch Records**: Permit ID, amount, timestamp, species
- **Cooperatives**: Name, members, allocated quotas, status

## Sustainability Features

- Hard limits on zone capacity prevent overfishing
- Quota tracking ensures fair resource distribution
- Seasonal restrictions protect breeding periods
- Historical data supports scientific management decisions

## License

MIT
