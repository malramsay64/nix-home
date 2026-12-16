{
  pkgs,
  config,
  availableSkills,
  ...
}:
let
  home = config.home.homeDirectory;
  trekUrl = "https://trek.malramsay.com/mcp";

  # Secrets for MCP servers are injected per-server with `op run` (1Password
  # desktop app auth, so first use prompts for approval). Only the op://
  # secret references live in the nix store; the resolved values exist solely
  # in the MCP server's process, never in pi's environment or the agent's
  # bash tool. https://www.1password.dev/get-started/secure-ai-access
  opRun = envFile: command: {
    command = "op";
    args = [
      "run"
      "--env-file=${envFile}"
      "--"
    ]
    ++ command;
  };
in
{
  zw.projects = [
    "${home}/Projects/nix-home"
    "${home}/Projects/kubelab"
    "${home}/Projects/jira-ui"
    "${home}/Projects/keyboards"
    "${home}/Projects/rmk"
    "${home}/Projects/personal_site"
    "${home}/Projects/skymap"
    "${home}/Projects/ha-automations"
    "${home}/Projects/homelab-services"
  ];

  claude.skills = builtins.attrValues availableSkills."awdemos"."opencode-superpowers" ++ [
    {
      name = "gf-df-trip";
      path = ./pi/skills/gf-df-trip;
    }
  ];

  home.packages = with pkgs; [
    helmfile
    rapidraw
    immich-go
    tea
    argocd
    zola
    wrangler
    llama-cpp-rocm
    forgejo-mcp
  ];

  # Delivered by home-manager as a generated personal plugin, so it lives
  # alongside (not inside) the mutable ~/.claude.json.
  programs.claude-code.mcpServers = {
    trek = {
      type = "http";
      url = trekUrl;
    };
    # https://github.com/homeassistant-ai/ha-mcp
    homeassistant =
      opRun
        (pkgs.writeText "homeassistant-claude-mcp.env" ''
          HOMEASSISTANT_TOKEN="op://Homelab/Home Assistant/mcp-token"
        '')
        [
          "uvx"
          "--python"
          "3.14"
          "ha-mcp@latest"
        ]
      // {
        env = {
          HOMEASSISTANT_URL = "https://homeassistant.malramsay.com";
          # ha-mcp has no read-only switch for stdio. Tool search hides the
          # full catalogue behind read/write/delete proxy tools, and the
          # write and delete proxies are denied below.
          ENABLE_TOOL_SEARCH = "true";
        };
      };
  };

  # Read-only Home Assistant access: only search and the read proxy are
  # permitted. The plugin prefix is the one home-manager's generated plugin
  # gives trek (mcp__plugin_hm_trek__*).
  programs.claude-code.settings.permissions = {
    allow = [
      "mcp__plugin_hm_homeassistant__ha_search_tools"
      "mcp__plugin_hm_homeassistant__ha_call_read_tool"
    ];
    deny = [
      "mcp__plugin_hm_homeassistant__ha_call_write_tool"
      "mcp__plugin_hm_homeassistant__ha_call_delete_tool"
    ];
  };

  pi.mcpServers = {
    trek.url = trekUrl;
    # Official Forgejo MCP server, speaks the /api/v1 API of the self-hosted
    # forge. Token scopes: read:user, read:repository, read:issue, and
    # write:repository/write:issue if PR and issue creation is wanted.
    # https://git.b4mad.industries/agentic-forges/forgejo-mcp
    forgejo =
      opRun
        (pkgs.writeText "forgejo-mcp.env" ''
          FORGEJO_ACCESS_TOKEN="op://Homelab/OpenWebUI/forgejo-mcp-token"
        '')
        [
          "forgejo-mcp"
          "--transport"
          "stdio"
          "--url"
          "https://git.malramsay.com"
        ];
    # https://github.com/homeassistant-ai/ha-mcp
    homeassistant =
      opRun
        (pkgs.writeText "homeassistant-mcp.env" ''
          HOMEASSISTANT_TOKEN="op://Homelab/Home Assistant/mcp-token"
        '')
        [
          "uvx"
          "ha-mcp@latest"
        ]
      // {
        env.HOMEASSISTANT_URL = "https://homeassistant.malramsay.com";
      };
  };
  pi.mcpAdapterOverrides.homeassistant.lifecycle = "lazy-keep-alive";

  programs.k9s.enable = true;
  programs.pi-coding-agent = {
    # Model providers (see pi/models.nix): local GPU models via the homelab
    # LiteLLM gateway, plus the built-in OpenCode Go hosted provider.
    models = import ./pi/models.nix;
    settings = {
      # Default to the hosted OpenCode Go fast model; local GPU models (litellm/*)
      # stay available for offline/cheap work. pi talks to Go directly so it sends
      # a per-conversation x-opencode-session (routing + prompt caching).
      defaultProvider = "opencode-go";
      defaultModel = "glm-5.3-flash";

      # Picker / Ctrl+P cycle: hosted Go coding models + the two local GPU models.
      # glm-5.3 is the enabled frontier-class option (kimi-k3 is workspace-disabled).
      enabledModels = [
        "opencode-go/qwen4-max"
        "opencode-go/qwen3.8-max"
        "opencode-go/deepseek-v4-pro"
        "opencode-go/deepseek-v4.1-flash"
        "opencode-go/qwen3.8-flash"
        "opencode-go/glm-5.3"
        "opencode-go/glm-5.3-flash"
        "litellm/qwen3.8-27b"
        "litellm/gemma4-12b"
      ];

      # Subagent role -> model binding. This is the source of truth mirrored as
      # documentation comments in kubelab apps/services/llm/templates/
      # litellm-config.yaml. Each role picks a Go model suited to its job.
      # defaultSubagentContext = "fresh" is set shared in pi.nix.
      subagents = {
        defaultModel = "opencode-go/glm-5.3-flash";
        defaultThinking = "low";
        agentOverrides = {
          oracle = {
            model = "opencode-go/glm-5.3";
            thinking = "high";
          };
          researcher = {
            model = "opencode-go/glm-5.3-flash";
          };
          reviewer = {
            model = "opencode-go/qwen-3.8-max";
            thinking = "medium";
          };
          scout = {
            model = "opencode-go/deepseek-v4.1-flash";
          };
          worker = {
            model = "opencode-go/glm-5.3-flash";
            thinking = "medium";
          };
        };
      };

      modelThinkingLevels."litellm/qwen3.8-27b" = "medium";
      # Qwen3.8 only has a 64K window (see pi/models.nix): compact later and
      # keep less verbatim so more of it is left for work between compactions.
      compaction.modelOverrides."litellm/qwen3.8-27b" = {
        reserveTokens = 12288;
        keepRecentTokens = 12000;
      };
    };
  };

  programs.ssh.settings = {
    # Cluster
    "k3s-node-01" = {
      HostName = "192.168.10.26";
      User = "core";
      IdentityFile = "~/.ssh/id_ed25519";
    };
    "k3s-syn-01" = {
      HostName = "192.168.10.27";
      User = "core";
      IdentityFile = "~/.ssh/id_ed25519";
    };

    # Home
    "hamilton" = {
      HostName = "192.168.10.10";
      User = "ironmal";
      Port = 29979;
      IdentityFile = "~/.ssh/id_ed25519";
      SetEnv.TERM = "xterm-256color";
    };

    # Git
    "git.malramsay.com" = {
      HostName = "git.malramsay.com";
      User = "git";
      IdentityFile = "~/.ssh/id_ed25519";
    };
  };
}
