{ buildNpmPackage, fetchgit }:

buildNpmPackage {
  pname = "typst-docs-mcp";
  version = "0.1.0";
  src = fetchgit {
    url = "https://forge.dikka.dev/lab/typst-agent-toolkit.git";
    rev = "0e218cfc80486c51ebb6fce53ef59f69440e4679";
    hash = "sha256-ml74QZiVHmLknYaXHWlVXNSMYXbcRPTD9dQYmyXvVD8=";
  };
  npmDepsHash = "sha256-2xQxlbuw2fY9fwvTka5lPEsqLrXfT2C1RUOcd03eKrg=";
  meta.mainProgram = "typst-docs-mcp";
}
