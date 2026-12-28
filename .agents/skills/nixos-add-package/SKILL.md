---
name: nixos-add-package
description: >-
  Add a package or program to the current NixOS host configuration, push and
  merge the change to GitHub via SSH, pre-build the NixOS flake, and provide
  the copy-pasteable Konsole command to switch. Use when the user asks to add,
  install, or enable a package or program in this NixOS repository.
---

# Add NixOS Package & Rebuild Flake

Follow this workflow whenever adding a program or package to a host in this NixOS flake repository.

## Steps

1. **Identify the target host**
   - Run `hostname` (unless the user explicitly names another host in `hosts/`).
   - Inspect `hosts/<host>/configuration.nix` (and `hosts/<host>/home.nix` if it is a user-only Home Manager option).

2. **Confirm the package attribute name**
   - Verify the exact `nixpkgs` attribute name (e.g., via `nix eval .#nixosConfigurations.<host>.pkgs.<attr>.meta.description` or checking existing host configs).
   - If the requested app has no official Linux client or multiple distinct alternatives exist, ask the user which option they prefer before editing.

3. **Create a branch and edit the config**
   - Ensure `main` is up to date and clean, then create a descriptive branch: `git checkout -b add-<pkg>-<host>`.
   - Add the package under the appropriate commented section in `hosts/<host>/configuration.nix` (or configure the relevant `programs.*` / `services.*` module if appropriate).

4. **Pre-build the flake (without `sudo`)**
   - Do **not** run `sudo nixos-rebuild switch` directly—Antigravity runs with `no new privileges`, so `sudo` will fail.
   - Instead, stage any new files if needed and run:
     ```bash
     nixos-rebuild build --flake .#<host>
     ```
   - Verify the build succeeds cleanly, then remove the temporary `result` symlink (`rm -f result`).

5. **Commit, push, and merge to `main` via SSH**
   - Commit the change on the feature branch with a clear message (e.g., `Add <pkg> to <host>`).
   - Push the branch to `origin`, merge it into `main` (`git checkout main && git merge --no-ff <branch>`), push `main`, and delete the temporary branch locally and on `origin`.

6. **Hand off the Konsole command**
   - End the response with a clean, single-line copy-pasteable command block for Konsole so the user can activate the already-built system closure immediately:
     ```bash
     cd /home/dave/nixos-config/NixOS && sudo nixos-rebuild switch --flake .#<host>
     ```
