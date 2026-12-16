export const preContent = `import { DeployTrinityRaffle } from "./DeployTrinityRaffle.s.sol";
import { DeployTrinityFastDice } from "./DeployTrinityFastDice.s.sol";`;
export const deploymentsLogic = `
    DeployTrinityRaffle deployTrinityRaffle = new DeployTrinityRaffle();
    deployTrinityRaffle.run();

    DeployTrinityFastDice deployTrinityFastDice = new DeployTrinityFastDice();
    deployTrinityFastDice.run();
`;
