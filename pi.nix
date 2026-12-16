{
  pkgs,
  lib,
  config,
  ...
}:
let
  cfg = config.programs.pi-coding-agent;
  jsonFormat = pkgs.formats.json { };

  # Language-server config for @ian-pascoe/pi-lsp, read from the `lsp` key in
  # settings.json. Mirrors the servers helix and mitos run (see
  # config/languages.toml); spell/grammar checkers and zizmor are included
  # since they only add diagnostics, and pi-lsp skips servers that lack the
  # capability a tool asks for. Python servers are launched via `uv run` so
  # each project's own pinned ruff/ty version is used (as declared in its
  # pyproject.toml/uv.lock) rather than a global one.
  pyLanguages = [
    {
      extensions = [
        ".py"
        ".pyi"
      ];
      languageId = "python";
    }
  ];

  mkUvPythonLsp =
    { tool, rootMarkers }:
    {
      command = "uv";
      args = [
        "run"
        tool
        "server"
      ];
      languages = pyLanguages;
      inherit rootMarkers;
    };

  lspConfig = {
    servers = {
      ty = mkUvPythonLsp {
        tool = "ty";
        rootMarkers = [
          "ty.toml"
          "pyproject.toml"
          "uv.lock"
          "setup.py"
          "requirements.txt"
          ".git"
        ];
      };
      ruff = mkUvPythonLsp {
        tool = "ruff";
        rootMarkers = [
          "pyproject.toml"
          "ruff.toml"
          ".ruff.toml"
          "uv.lock"
          "setup.py"
          "requirements.txt"
          ".git"
        ];
      };
      rust-analyzer = {
        command = "rust-analyzer";
        languages = [
          {
            extensions = [ ".rs" ];
            languageId = "rust";
          }
        ];
        requireRootMarker = true;
        rootMarkers = [
          "Cargo.toml"
          ".git"
        ];
      };
      tinymist = {
        command = "tinymist";
        languages = [
          {
            extensions = [ ".typ" ];
            languageId = "typst";
          }
        ];
        rootMarkers = [ ".git" ];
      };
      marksman = {
        command = "marksman";
        args = [ "server" ];
        languages = [
          {
            extensions = [
              ".md"
              ".markdown"
            ];
            languageId = "markdown";
          }
        ];
        rootMarkers = [
          ".git"
          ".marksman"
        ];
      };
      taplo = {
        command = "taplo";
        args = [
          "lsp"
          "stdio"
        ];
        languages = [
          {
            extensions = [ ".toml" ];
            languageId = "toml";
          }
        ];
        rootMarkers = [ ".git" ];
      };
      yaml-language-server = {
        command = "yaml-language-server";
        args = [ "--stdio" ];
        languages = [
          {
            extensions = [
              ".yaml"
              ".yml"
            ];
            languageId = "yaml";
          }
        ];
        rootMarkers = [ ".git" ];
      };
      zizmor = {
        command = "zizmor";
        args = [ "--lsp" ];
        languages = [
          {
            extensions = [
              ".yaml"
              ".yml"
            ];
            languageId = "yaml";
          }
        ];
        rootMarkers = [
          ".git"
          ".github"
        ];
      };
      typos-lsp = {
        command = "typos-lsp";
        languages = [
          {
            extensions = [
              ".py"
              ".pyi"
            ];
            languageId = "python";
          }
          {
            extensions = [ ".rs" ];
            languageId = "rust";
          }
          {
            extensions = [
              ".md"
              ".markdown"
            ];
            languageId = "markdown";
          }
          {
            extensions = [ ".toml" ];
            languageId = "toml";
          }
          {
            extensions = [
              ".yaml"
              ".yml"
            ];
            languageId = "yaml";
          }
          {
            extensions = [ ".typ" ];
            languageId = "typst";
          }
          {
            extensions = [ ".txt" ];
            languageId = "plaintext";
          }
          {
            extensions = [ ".nix" ];
            languageId = "nix";
          }
          {
            extensions = [ ".sh" ];
            languageId = "shellscript";
          }
        ];
        rootMarkers = [ ".git" ];
      };
      harper-ls = {
        command = "harper-ls";
        args = [ "--stdio" ];
        languages = [
          {
            extensions = [
              ".md"
              ".markdown"
            ];
            languageId = "markdown";
          }
          {
            extensions = [ ".typ" ];
            languageId = "typst";
          }
          {
            extensions = [ ".txt" ];
            languageId = "plaintext";
          }
        ];
        rootMarkers = [ ".git" ];
        settings = {
          harper-ls = {
            dialect = "Australian";
          };
        };
      };
    };
  };

  mcpServerType = lib.types.attrsOf jsonFormat.type;
in
{
  options.pi = {
    mcpServers = lib.mkOption {
      type = mcpServerType;
      default = { };
      description = ''
        MCP servers written to <configDir>/mcp.json, read by both Pi and
        pi-mcp-adapter. Keep entries to fields in Pi's mcp.json schema.
      '';
    };
    mcpAdapterOverrides = lib.mkOption {
      type = mcpServerType;
      default = { };
      description = ''
        pi-mcp-adapter-only per-server fields (e.g. lifecycle), written to
        <configDir>/mcp-adapter.json so they stay out of Pi's mcp.json.
      '';
    };
  };

  config = {
    # Servers shared by every profile; profiles add their own in home.nix/work.nix.
    pi.mcpServers = {
      github = {
        url = "https://api.githubcopilot.com/mcp/";
        # Copilot's endpoint 401s without a bearer token and its OAuth
        # server doesn't support dynamic client registration, so use the
        # gh CLI token instead. "!" runs the command at connect time.
        headers.Authorization = "!echo Bearer $(gh auth token)";
      };
      kubernetes = {
        command = "npx";
        args = [
          "-y"
          "mcp-server-kubernetes"
        ];
      };
      nixos = {
        command = "uvx";
        args = [ "mcp-nixos" ];
      };
      context7 = {
        command = "npx";
        args = [
          "-y"
          "@upstash/context7-mcp"
        ];
      };
    };

    programs.pi-coding-agent = {
      enable = true;

      # Extra tools on PATH for the pi agent, beyond what shared.nix already
      # installs (nodejs, uv, ruff, ty, duckdb, jq, ripgrep, fd, jujutsu).
      extraPackages = with pkgs; [
        bun
        kubectl
        kubernetes-helm
        terraform
        awscli2
        yq-go
        httpie
      ];

      # Profile-specific provider/model defaults live in home.nix and work.nix.
      settings = {
        theme = "dark";
        compaction.enabled = true;
        retry = {
          enabled = true;
          maxRetries = 3;
        };

        # pi-subagents uses fresh context by default, while its builtin agents
        # still inherit repository instructions. Keep that behavior explicit so
        # children don't accidentally rely on unrelated parent conversation.
        subagents.defaultSubagentContext = "fresh";

        # pi-lsp: LSP diagnostics and navigation tools exposed to the agent.
        #   https://www.npmjs.com/package/@ian-pascoe/pi-lsp
        # pi-mcp-adapter: connect pi to MCP servers.
        #   https://www.npmjs.com/package/pi-mcp-adapter
        # pi-subagents: dispatch subagents via a `subagent` tool.
        #   https://www.npmjs.com/package/pi-subagents
        # Disabled: superpowers (git:github.com/obra/superpowers), pi-lens.
        # Navigation tools @ian-pascoe/pi-lsp keeps behind codemode by default:
        # find implementations, type definitions, and call hierarchy.
        defaultTools = [
          "+lsp_goto_implementation"
          "+lsp_goto_type_definition"
          "+lsp_call_hierarchy"
          "+lsp_incoming_calls"
          "+lsp_outgoing_calls"
        ];

        # Language servers for @ian-pascoe/pi-lsp (see lspConfig above).
        lsp = lspConfig;

        packages = [
          "npm:@ian-pascoe/pi-lsp"
          "npm:pi-mcp-adapter"
          # Pin the extension so declarative installs are reproducible.
          "npm:pi-subagents@0.81.0"
          "npm:pi-web-access"
          # /usage command: shows the current provider's daily & weekly limits.
          #   https://www.npmjs.com/package/pi-usage
          "npm:pi-usage"
        ];

        # Locally managed extensions (installed below). pi-mcp-adapter supplies
        # its own /mcp command, so disable Pi's built-in MCP extension to avoid
        # loading two extensions that register /mcp.
        extensions = [
          "-builtin:mcp"
          "extensions/permission-gate.ts"
          "extensions/intelligent-find.ts"
        ];
      };

      # Global instructions written to <configDir>/AGENTS.md.
      context = ./pi/context.md;
    };

    home.file = lib.mapAttrs' (name: value: lib.nameValuePair "${cfg.configDir}/${name}" value) (
      {
        "extensions/permission-gate.ts".source = ./pi/extensions/permission-gate.ts;
        "extensions/intelligent-find.ts".source = ./pi/extensions/intelligent-find.ts;
        "mcp.json".source = jsonFormat.generate "pi-mcp.json" { mcpServers = config.pi.mcpServers; };
        # User-level skills, discovered from <configDir>/skills/.
        "skills/gf-df-trip".source = ./pi/skills/gf-df-trip;
      }
      // lib.optionalAttrs (config.pi.mcpAdapterOverrides != { }) {
        "mcp-adapter.json".source = jsonFormat.generate "pi-mcp-adapter.json" {
          mcpServers = config.pi.mcpAdapterOverrides;
        };
      }
    );
  };
}
