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
