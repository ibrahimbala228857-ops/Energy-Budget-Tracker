# Energy Budget Tracker

A Clarity smart contract system for managing mental and physical energy allocation across daily tasks. The Energy Budget Tracker helps users optimize their productivity by predicting energy depletion and automatically scheduling recovery time.

## Overview

The Energy Budget Tracker consists of two interconnected smart contracts that work together to help users manage their energy resources effectively:

1. **Depletion Predictor**: Analyzes historical energy drain patterns to warn users when they're overcommitted
2. **Recharge Scheduler**: Automatically blocks recovery time based on energy levels and commitments

## Features

### Depletion Predictor Contract
- Track energy expenditure for different task types
- Record historical energy drain patterns
- Predict when users are overcommitted based on past data
- Alert users before energy depletion reaches critical levels
- Provide personalized warnings based on individual energy profiles

### Recharge Scheduler Contract
- Automatically schedule recovery periods
- Block time for rest and recharge activities
- Adjust schedules based on current energy levels
- Prevent over-scheduling during low-energy periods
- Maintain optimal work-rest balance

## Smart Contract Architecture

The system uses two independent Clarity smart contracts:

- `depletion-predictor.clar`: Manages energy tracking, prediction, and warning systems
- `recharge-scheduler.clar`: Handles recovery time scheduling and energy restoration

Each contract operates independently without cross-contract calls or trait usage, ensuring simplicity and security.

## Use Cases

- **Productivity Management**: Track energy across work tasks and personal commitments
- **Burnout Prevention**: Receive warnings before reaching critical energy depletion
- **Work-Life Balance**: Automatically schedule recovery time to maintain health
- **Performance Optimization**: Learn from historical patterns to improve energy allocation
- **Time Blocking**: Reserve protected time for rest and restoration

## Getting Started

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) installed
- Basic understanding of Clarity smart contracts
- Stacks wallet for deployment (optional)

### Installation

```bash
# Clone the repository
git clone https://github.com/ibrahimbala228857-ops/Energy-Budget-Tracker.git

# Navigate to the project directory
cd Energy-Budget-Tracker

# Check contract syntax
clarinet check
```

### Development

```bash
# Create a new contract
clarinet contract new <contract-name>

# Run tests
npm test

# Deploy to testnet
clarinet deploy --testnet
```

## Contract Functions

### Depletion Predictor
- `track-energy`: Record energy expenditure for tasks
- `predict-depletion`: Analyze patterns and predict future depletion
- `set-warning-threshold`: Configure alert levels
- `get-energy-status`: Check current energy state
- `get-historical-data`: Retrieve past energy drain records

### Recharge Scheduler
- `schedule-recovery`: Block time for recharge activities
- `cancel-recovery`: Remove scheduled recovery periods
- `update-energy-level`: Adjust current energy status
- `get-recovery-schedule`: View upcoming recovery blocks
- `auto-schedule`: Automatically create recovery periods

## Data Structures

The contracts utilize efficient data maps and variables to store:
- User energy levels and capacities
- Task types and their energy costs
- Historical energy drain patterns
- Scheduled recovery periods
- Warning thresholds and preferences

## Security Considerations

- All functions include proper authorization checks
- Data privacy is maintained through principal-based access control
- Input validation prevents invalid energy values
- Emergency functions allow users to reset their data if needed

## Testing

The project includes comprehensive test suites:

```bash
# Run all tests
npm test

# Run specific contract tests
npm test -- depletion-predictor
npm test -- recharge-scheduler
```

## Contributing

Contributions are welcome! Please follow these guidelines:
1. Fork the repository
2. Create a feature branch
3. Make your changes with clear commit messages
4. Add tests for new functionality
5. Submit a pull request

## License

This project is open source and available under the MIT License.

## Support

For questions, issues, or feature requests, please open an issue on GitHub.

## Roadmap

- [ ] Integration with calendar systems
- [ ] Mobile app interface
- [ ] Advanced machine learning for predictions
- [ ] Social features for group energy management
- [ ] Wearable device integration for real-time energy tracking

## Acknowledgments

Built with Clarity on the Stacks blockchain for transparent and secure energy management.

---

**Co-Authored-By: Warp <agent@warp.dev>**
