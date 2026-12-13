{
  providers = {
    # LOCAL models: served by the homelab LiteLLM gateway from the GPU node
    # (llama-swap). Display names carry "(local)" so they're unmistakable next
    # to the hosted OpenCode Go models below.
    litellm = {
      name = "LiteLLM (local GPU)";
      baseUrl = "https://llm.malramsay.com/v1";
      api = "openai-completions";
      # Resolved lazily by pi at request time (never cached, never in the shell
      # env). Read straight from the cluster Secret — works even when the
      # 1Password desktop app isn't running (e.g. an SSH session on snyder),
      # unlike `op read`. The Secret is itself ESO-synced from 1Password.
      apiKey = "!kubectl -n llm get secret llm-secrets -o jsonpath='{.data.litellm-master-key}' | base64 -d";
      models = [
        {
          # Multimodal (mmproj loaded) dense reasoning model. Served with 64K of
          # its 256K max context (kubelab apps/services/llm
          # qwen3827bContextSize) to fit the 16GB card.
          id = "qwen4-35b";
          name = "Qwen4 35B A3B(local)";
          reasoning = true;
          input = [
            "text"
            "image"
          ];
          contextWindow = 122000;
          # Kept well under half the window so replies don't crowd out context.
          maxTokens = 16384;
        }
        {
          # Multimodal (mmproj loaded) dense reasoning model. Served with 64K of
          # its 256K max context (kubelab apps/services/llm
          # qwen3827bContextSize) to fit the 16GB card.
          id = "qwen3.8-27b";
          name = "Qwen3.8 27B (local)";
          reasoning = true;
          input = [
            "text"
            "image"
          ];
          contextWindow = 65536;
          # Kept well under half the window so replies don't crowd out context.
          maxTokens = 16384;
        }
        {
          id = "gemma4-12b";
          name = "Gemma 4 12B (local)";
          input = [
            "text"
            "image"
          ];
          # Production context override (kubelab gemma412bContextSize).
          contextWindow = 131072;
        }
      ];
    };

    # HOSTED models: OpenCode Go is a built-in pi provider (auth via auth.json /
    # `opencode` login). pi talks to Go DIRECTLY — it sends a per-conversation
    # x-opencode-session, which Go requires for routing + prompt caching. We only
    # override display names here to tag them "(Go)" so they're easy to tell apart
    # from the local models above. The LiteLLM gateway ALSO exposes these (as
    # `go/<id>`) for non-pi clients; pi prefers the direct route for real caching.
    opencode-go = {
      name = "OpenCode Go (hosted)";
      modelOverrides = {
        "deepseek-v4.1-flash".name = "DeepSeek V4.1 Flash (Go)";
        "qwen3.8-flash".name = "Qwen3.8 Flash (Go)";
        "deepseek-v4-pro".name = "DeepSeek V4 Pro (Go)";
        "glm-5.3-flash".name = "GLM-5.3 Flash (Go)";
        # Frontier-class open flagship — the enabled frontier option. kimi-k3 is
        # disabled in the workspace; enable it in the OpenCode console, then add
        # `"kimi-k3".name = "Kimi K3 (Go, frontier)";` here.
        "qwen4-max".name = "Qwen4 Max (Go, frontier)";
        "glm-5.3".name = "GLM-5.3 (Go, frontier)";
      };
    };
  };
}
