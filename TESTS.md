create a series of scenario tests...

they must

1. reset state
2. set state (files local/remote, database, file properties, etc.)
3. take action as a series of steps and verify


Scenarios are essentially an action and a current state.
So, given a state: ensure the series of steps that follow, and the final state.

So some way to represent state as an object that can be validated.
Also declared... ie like nix, we decalre teh state and it then exists as such (perhaps we actually do this with nix? I think so... a derivation for each test...)

And some way to define a step, and a check for that step.

I wonder if ansible is the answer for this... ie discovering start and finish state, and testing steps along the way.
