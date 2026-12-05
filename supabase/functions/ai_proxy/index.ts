import { serve } to serve from "https://deno.land/std@0.224.0/http/server.ts";
import { serveCors } from "https://deno.land/x/serve_cors@1.2.1/mod.ts";

serveCors(
  async (req) => {
    // Only allow POST
    if (req.method !== 'POST') {
      return new Response(
        JSON.stringify({ error: 'Method not allowed' }),
        { headers: { 'Content-Type': 'application/json' }, status: 405 }
      );
    }

    try {
      const body = await req.json();
      const { userMessage, task, rlsContext } = body;

      if (!userMessage) {
        return new Response(
          JSON.stringify({ error: 'userMessage is required' }),
          { headers: { 'Content-Type': 'application/json' }, status: 400 }
        );
      }

      // Check feature flag - in production, this would query Supabase
      // For now, we allow the request; the server-side SQL function handles the gate

      // Provider order: Gemini Flash -> Groq -> OpenRouter (free models)
      const providers = [
        {
          name: 'GEMINI_FLASH',
          apiKey: Deno.env.get('GEMINI_API_KEY'),
          endpoint: 'https://generativelanguage.googleapis.com/v1beta/models/gemini-1.5-flash:generateContent',
        },
        {
          name: 'GROQ',
          apiKey: Deno.env.get('GROQ_API_KEY'),
          endpoint: 'https://api.groq.com/openai/v1/chat/completions',
        },
        {
          name: 'OPENROUTER',
          apiKey: Deno.env.get('OPENROUTER_API_KEY'),
          endpoint: 'https://openrouter.ai/api/v1/chat/completions',
        },
      ];

      let lastError: any = null;

      for (const provider of providers) {
        try {
          // Skip if no API key configured
          if (!provider.apiKey) {
            console.log(`Skipping ${provider.name}: no API key configured`);
            continue;
          }

          let response: Response;

          switch (provider.name) {
            case 'GEMINI_FLASH': {
              const prompt = {
                contents: [{
                  role: 'user',
                  parts: [{ text: userMessage }],
                }],
              };

              const timeoutMs = 25000; // 25 second timeout
              const abortController = new AbortController();
              const timeoutId = setTimeout(() => abortController.abort(), timeoutMs);

              response = await fetch(`${provider.endpoint}?key=${provider.apiKey}`, {
                method: 'POST',
                headers: {
                  'Content-Type': 'application/json',
                },
                body: JSON.stringify(prompt),
                signal: abortController.signal,
              });

              clearTimeout(timeoutId);

              if (!response.ok) {
                const errText = await response.text();
                throw new Error(`Gemini API error: ${response.status} - ${errText}`);
              }

              const data = await response.json();
              // Extract the text from Gemini response
              const text = data.candidates?.[0]?.content?.parts?.[0]?.text;
              if (text) {
                // Log success
                console.log(`Gemini Flash succeeded`);
                return new Response(
                  JSON.stringify({
                    answer: text,
                    provider: 'GEMINI_FLASH',
                    model: 'gemini-1.5-flash',
                    tokensUsed: data.usageMetadata?.tokenCount ?? 0,
                    latencyMs: Date.now() - (timeoutId ? 0 : 0), // simplified
                    error: null,
                  }),
                  { headers: { 'Content-Type': 'application/json' } }
                );
              }
              throw new Error('Gemini returned no text');
            }

            case 'GROQ': {
              const timeoutMs = 25000;
              const abortController = new AbortController();
              const timeoutId = setTimeout(() => abortController.abort(), timeoutMs);

              response = await fetch(provider.endpoint, {
                method: 'POST',
                headers: {
                  'Content-Type': 'application/json',
                  'Authorization': `Bearer ${provider.apiKey}`,
                },
                body: JSON.stringify({
                  model: 'llama3-groq-70b-8192',
                  messages: [{ role: 'user', content: userMessage }],
                  temperature: 0.7,
                }),
                signal: abortController.signal,
              });

              clearTimeout(timeoutId);

              if (!response.ok) {
                const errText = await response.text();
                throw new Error(`Groq API error: ${response.status} - ${errText}`);
              }

              const data = await response.json();
              const text = data.choices?.[0]?.message?.content;
              if (text) {
                console.log(`Groq succeeded`);
                return new Response(
                  JSON.stringify({
                    answer: text,
                    provider: 'GROQ',
                    model: 'llama3-groq-70b-8192',
                    tokensUsed: data.usage?.total_tokens ?? 0,
                    latencyMs: Date.now() - (timeoutId ? 0 : 0),
                    error: null,
                  }),
                  { headers: { 'Content-Type': 'application/json' } }
                );
              }
              throw new Error('Groq returned no text');
            }

            case 'OPENROUTER': {
              const timeoutMs = 25000;
              const abortController = new AbortController();
              const timeoutId = setTimeout(() => abortController.abort(), timeoutMs);

              response = await fetch(provider.endpoint, {
                method: 'POST',
                headers: {
                  'Content-Type': 'application/json',
                  'Authorization': `Bearer ${provider.apiKey}`,
                  'HTTP-Referer': Deno.env.get('SITE_URL') || '',
                  'X-Title': 'Al-Rif-AI-Copilot',
                },
                body: JSON.stringify({
                  model: 'anthropic/claude-3.5-sonnet:free',
                  messages: [{ role: 'user', content: userMessage }],
                  temperature: 0.7,
                }),
                signal: abortController.signal,
              });

              clearTimeout(timeoutId);

              if (!response.ok) {
                const errText = await response.text();
                throw new Error(`OpenRouter API error: ${response.status} - ${errText}`);
              }

              const data = await response.json();
              const text = data.choices?.[0]?.message?.content;
              if (text) {
                console.log(`OpenRouter succeeded`);
                return new Response(
                  JSON.stringify({
                    answer: text,
                    provider: 'OPENROUTER',
                    model: 'anthropic/claude-3.5-sonnet:free',
                    tokensUsed: data.usage?.total_tokens ?? 0,
                    latencyMs: Date.now() - (timeoutId ? 0 : 0),
                    error: null,
                  }),
                  { headers: { 'Content-Type': 'application/json' } }
                );
              }
              throw new Error('OpenRouter returned no text');
            }
          }
        } catch (error) {
          lastError = error;
          console.log(`${provider.name} failed: ${error.message}`);
          // Continue to next provider
        }
      }

      // All providers failed
      return new Response(
        JSON.stringify({
          answer: null,
          provider: null,
          model: null,
          tokensUsed: 0,
          latencyMs: 0,
          error: lastError?.message ?? 'All AI providers are unavailable.',
        }),
        { headers: { 'Content-Type': 'application/json' }, status: 503 }
      );

    } catch (error) {
      console.error('AI proxy unexpected error:', error);
      return new Response(
        JSON.stringify({ error: 'Internal server error', detail: error.message }),
        { headers: { 'Content-Type': 'application/json' }, status: 500 }
      );
    }
  },
  { 
    cors: {
      origin: '*',
      methods: ['POST', 'OPTIONS'],
      headers: ['Content-Type', 'Authorization'],
    }
  }
);