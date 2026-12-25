{ repoRoot, ... }:

{
  programs.nh = {
    enable = true;
    flake = repoRoot;
  };
}
