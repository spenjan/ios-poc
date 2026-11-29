# ios-poc

A rapid-prototype lab for iOS build concepts.

## Convention

- `main` stays clean: it holds only this README (and `.gitignore`).
- Every proof of concept lives on its own branch named `poc/<short-name>`.
- A branch's final state is the record of that POC. Branches are **not** merged to `main`.
- Each POC branch carries its own README describing how to build and run it.

## Starting a new POC

```bash
git switch main && git pull
git switch -c poc/<name>
# build the prototype, commit, push:
git push -u origin poc/<name>
```

Then switch back to `main` and add a row to the index below:

```bash
git switch main
# edit README.md, add the row
git commit -am "Index: poc/<name>" && git push
```

## Index

| Branch | Concept | Status | Notes |
| ------ | ------- | ------ | ----- |
| [`poc/hello-world`](https://github.com/spenjan/ios-poc/tree/poc/hello-world) | Minimal SwiftUI app proving build, signing, and device install | Done | Personal team LGQ7A69GG9 |
| [`poc/ai-gatekeeper`](https://github.com/spenjan/ios-poc/tree/poc/ai-gatekeeper) | Block chosen apps; unlock by giving a spoken reason judged by an on-device AI (Screen Time APIs, Speech, Foundation Models) | In progress | iOS 26, no network. TestFlight needs Apple's Family Controls distribution approval |
| [`poc/troll-gatekeeper`](https://github.com/spenjan/ios-poc/tree/poc/troll-gatekeeper) | Animation showcase: 5 swipeable grumpy troll gatekeepers, each a different technique (SwiftUI Canvas, Metal shaders, SpriteKit, RealityKit, Core Animation); speak to them, they answer with lip-synced canned lines | In progress | iOS 26, on-device speech + TTS, no network |
