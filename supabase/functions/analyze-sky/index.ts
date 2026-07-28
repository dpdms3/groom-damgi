const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const defaultModel = "gemini-3.5-flash-lite";
const maxBase64Length = 12 * 1024 * 1024;
const cloudTypeNames = [
  "cumulus",
  "stratus",
  "cirrus",
  "cirrocumulus",
  "altocumulus",
  "nimbostratus",
  "cumulonimbus",
  "stratocumulus",
  "kelvinHelmholtz",
  "shell",
  "pouch",
  "nightGlow",
  "longBand",
  "cat",
  "puppy",
  "rabbit",
  "heart",
  "dino",
  "bear",
  "sunset",
  "sunrise",
  "moonCloud",
  "starryNight",
  "rainbow",
  "snow",
  "lightning",
  "fog",
  "moonHalo",
] as const;

type CloudTypeName = (typeof cloudTypeNames)[number];

type GeminiSkyAnalysis = {
  isSkyPhoto?: unknown;
  cloudType?: unknown;
  cloudName?: unknown;
  confidence?: unknown;
  description?: unknown;
  similarShape?: unknown;
  scoreTotal?: unknown;
  scoreComposition?: unknown;
  scoreColor?: unknown;
  scoreSharpness?: unknown;
};

type SkyAnalysisResponse = {
  isSkyPhoto: boolean;
  cloudType: CloudTypeName | null;
  cloudName: string;
  confidence: number;
  description: string;
  similarShape: string | null;
  scoreTotal: number;
  scoreComposition: number;
  scoreColor: number;
  scoreSharpness: number;
};

Deno.serve(async (request) => {
  if (request.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  if (request.method !== "POST") {
    return jsonResponse({ error: "Method not allowed." }, 405);
  }

  const apiKey = Deno.env.get("GEMINI_API_KEY");
  if (!apiKey) {
    return jsonResponse({ error: "GEMINI_API_KEY is not configured." }, 500);
  }

  let requestBody: Record<string, unknown>;
  try {
    requestBody = await request.json();
  } catch (_) {
    return jsonResponse({ error: "Request body must be valid JSON." }, 400);
  }

  const photoDataUrl = readString(requestBody.photoDataUrl);
  const capturedAt = readString(requestBody.capturedAt);
  const image = parseImageDataUrl(photoDataUrl);
  if (!image) {
    return jsonResponse({ error: "photoDataUrl must be a base64 image data URL." }, 400);
  }

  if (image.base64.length > maxBase64Length) {
    return jsonResponse({ error: "Image is too large to analyze." }, 413);
  }

  const model = Deno.env.get("GEMINI_MODEL") ?? defaultModel;
  const endpoint = "https://generativelanguage.googleapis.com/v1beta/interactions";

  const geminiResponse = await fetch(endpoint, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      "x-goog-api-key": apiKey,
    },
    body: JSON.stringify({
      model,
      input: [
        { type: "text", text: buildPrompt(capturedAt) },
        {
          type: "image",
          data: image.base64,
          mime_type: image.mimeType,
        },
      ],
      response_format: {
        type: "text",
        mime_type: "application/json",
        schema: analysisSchema(),
      },
    }),
  });

  const geminiPayload = await readJsonSafely(geminiResponse);
  if (!geminiResponse.ok) {
    return jsonResponse(
      {
        error: "Gemini analysis failed.",
        status: geminiResponse.status,
        details: sanitizeGeminiError(geminiPayload),
      },
      geminiResponse.status,
    );
  }

  const text = extractGeminiText(geminiPayload);
  if (!text) {
    return jsonResponse({ error: "Gemini returned an empty analysis." }, 502);
  }

  const parsed = parseJsonText(text);
  if (!parsed) {
    return jsonResponse({ error: "Gemini returned invalid JSON." }, 502);
  }

  return jsonResponse(normalizeAnalysis(parsed), 200);
});

function buildPrompt(capturedAt: string): string {
  const capturedAtHint = buildCapturedAtHint(capturedAt);

  return [
    "Analyze the image for the Groom Damgi sky collection app.",
    "Return only JSON that matches the provided schema.",
    "Use Korean for cloudName, description, and similarShape.",
    "Do not use external tools, search, maps, or grounding.",
    "If the image does not clearly contain sky or clouds, set isSkyPhoto to false and cloudType to none.",
    "Choose exactly one cloudType from the enum when isSkyPhoto is true.",
    "Distinguish cirrocumulus (비늘구름) from altocumulus (양떼구름) carefully before choosing.",
    "Choose cirrocumulus when the cloud elements are very small, fine, tightly repeated, and look like fish scales, ripples, grains, or a delicate high-cloud texture with little shadow or thickness.",
    "Choose altocumulus when the cloud elements are larger, rounded, puffy, grouped like a flock of sheep, and may show gray shading, thickness, or individual cotton-like lumps.",
    "If uncertain between cirrocumulus and altocumulus, prefer cirrocumulus for tiny pattern-like texture and prefer altocumulus for visibly puffy or lump-like cloudlets.",
    "When cloudType is cirrocumulus, use cloudName 비늘구름; when cloudType is altocumulus, use cloudName 양떼구름.",
    "Use these additional cloud type rules before deciding:",
    "Choose cumulus (뭉게구름) for bright white, rounded, cotton-like cloud masses with clear puffy tops and relatively flat bases; do not use it for many tiny repeated cloudlets.",
    "Choose stratus (층구름) for a broad, low, even sheet that covers much of the sky in a uniform gray or white layer; if rounded lumps are visible, consider stratocumulus instead.",
    "Choose cirrus (새털구름) for thin, high, wispy streaks shaped like feathers, hair, or fine brush strokes; if it is made of many small grains, consider cirrocumulus instead.",
    "Choose nimbostratus (비구름) for a thick, dark, widespread rain or snow cloud layer that makes the sky look heavy and overcast; if the cloud towers upward dramatically, consider cumulonimbus instead.",
    "Choose cumulonimbus (소나기구름) for very tall, towering storm clouds, anvil or mushroom-like tops, strong shower structure, or visually stormy vertical growth.",
    "Choose stratocumulus (두루마리구름) for low, broad cloud layers broken into rounded rolls, patches, or connected lumpy sheets; if it is completely smooth and uniform, choose stratus instead.",
    "Choose kelvinHelmholtz (파도구름) only when the cloud edge clearly forms repeated curling waves, hooks, or breaking wave crests.",
    "Choose shell (조개구름) only when the cloud has a fan-like, scallop-like, rounded shell curve, or layered curved bands resembling a seashell.",
    "Choose pouch (주머니구름) only when rounded pouch-like bulges hang downward from the underside of a cloud layer; do not use it for cloud towers rising upward.",
    "Choose nightGlow (밤빛구름) for high clouds glowing silver, blue, or pearly after sunset or before sunrise against a darker twilight sky.",
    "Choose longBand (긴띠구름) for a long, narrow horizontal or diagonal band stretching across the sky; be cautious with a single airplane contrail unless it dominates the sky like a cloud band.",
    "Choose moonCloud (달구름) when the moon is visible with clouds crossing, surrounding, or lit by the moon; if a clear ring surrounds the moon, choose moonHalo instead.",
    "Choose starryNight (별밤하늘) when stars are visible and are a main part of the night sky; if the moon or moonlit clouds dominate, consider moonCloud.",
    "Choose rainbow (무지개) only when a real rainbow-colored arc or band is clearly visible; do not use it for lens flare, color noise, or generic colorful sky.",
    "Choose snow (눈구름) when snow is falling, snow-bearing clouds are evident, or the sky has a snowy winter-white atmosphere; do not use it for ordinary white clouds alone.",
    "Choose lightning (번개구름) only when a lightning bolt or clear lightning flash is visible; do not use it for dark clouds without lightning.",
    "Choose fog (안개하늘) when fog, mist, or haze visibly reduces clarity and softens the sky or background; if it is only an overcast cloud sheet, choose stratus.",
    "Choose moonHalo (달무리) only when a circular halo or ring around the moon is clearly visible.",
    "For rare or phenomena types, require clear visual evidence; if the evidence is weak, choose the closest ordinary meteorological cloud type instead.",
    "If a cloud clearly resembles one of the special shape types (cat, puppy, rabbit, heart, dino, bear), choose that special cloudType instead of the meteorological cloud type.",
    "Only use a special shape type when the resemblance is visually clear and likely recognizable to an ordinary user.",
    "If the resemblance is weak or ambiguous, choose the meteorological cloud type and put the possible resemblance in similarShape.",
    "Use capturedAt as an important hint for sunrise vs sunset.",
    "If the photo has warm low-angle light and the local hour is between 04:00 and 10:00, prefer sunrise.",
    "If the photo has warm low-angle light and the local hour is between 16:00 and 21:00, prefer sunset.",
    "Do not label ordinary daylight as sunrise or sunset based only on time; warm low-angle light must be visible.",
    "If capturedAt is unknown or the visual evidence clearly contradicts the time, rely on visual evidence.",
    "Keep confidence between 0 and 1.",
    "Score the photo quality, not the rarity of the cloud type.",
    "Do not reuse a generic default score such as 88. Scores must reflect visible differences in the image.",
    "scoreComposition measures how well the sky/clouds are framed: 90-100 means sky/clouds are the clear main subject with stable framing and almost no distracting objects; 75-89 means sky/clouds are clear but buildings, wires, windows, people, or indoor elements slightly distract; 55-74 means sky is visible but other objects dominate or clouds are awkwardly placed; 30-54 means sky/clouds are small, obstructed, or hard to judge; 0-29 means composition cannot be judged as a sky photo.",
    "scoreColor measures natural color and contrast: 90-100 means sky color, sunset color, or cloud contrast is vivid and natural; 75-89 means colors are pleasant and natural but not especially dramatic; 55-74 means colors are muted or flat but sky color is still readable; 30-54 means exposure is too bright/dark or color information is weak; 0-29 means color is broken or nearly impossible to judge.",
    "scoreSharpness measures focus, shake, compression, and noise: 90-100 means cloud edges and sky detail are crisp with little blur; 75-89 means mostly clear with slight blur or compression; 55-74 means clouds are identifiable but blur/noise/shake is noticeable; 30-54 means focus/detail is poor; 0-29 means too blurry or broken to analyze.",
    "For ordinary usable sky photos, prefer scores spread across 65-90 instead of clustering around one value.",
    "Return scoreTotal as 0; the server will calculate it from the three detailed scores.",
    capturedAtHint,
    `Allowed cloudType values: ${cloudTypeNames.join(", ")}, none.`,
  ].join("\n");
}

function buildCapturedAtHint(capturedAt: string): string {
  const value = capturedAt.trim();
  if (!value) {
    return "Captured at: unknown.";
  }

  const localParts = value.match(
    /^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})(?::(\d{2}))?/,
  );
  const hasTimeZone = /(?:Z|[+-]\d{2}:?\d{2})$/.test(value);
  if (localParts && !hasTimeZone) {
    const [, year, month, day, hour, minute, second = "00"] = localParts;
    return [
      `Captured at: ${value}.`,
      `Device local time hint: ${year}-${month}-${day} ${hour}:${minute}:${second}.`,
      "No timezone offset was provided; treat this as the user's local device time, usually Korea time (UTC+09:00) for this app.",
    ].join("\n");
  }

  const parsed = new Date(value);
  if (Number.isNaN(parsed.getTime())) {
    return `Captured at: ${value}. Local time could not be parsed.`;
  }

  const koreaTime = new Date(parsed.getTime() + 9 * 60 * 60 * 1000);
  return [
    `Captured at: ${value}.`,
    `Korea local time hint (UTC+09:00): ${formatUtcDateTime(koreaTime)}.`,
  ].join("\n");
}

function formatUtcDateTime(date: Date): string {
  const year = date.getUTCFullYear();
  const month = pad2(date.getUTCMonth() + 1);
  const day = pad2(date.getUTCDate());
  const hour = pad2(date.getUTCHours());
  const minute = pad2(date.getUTCMinutes());
  const second = pad2(date.getUTCSeconds());
  return `${year}-${month}-${day} ${hour}:${minute}:${second}`;
}

function pad2(value: number): string {
  return value.toString().padStart(2, "0");
}

function analysisSchema() {
  return {
    type: "object",
    required: [
      "isSkyPhoto",
      "cloudType",
      "cloudName",
      "confidence",
      "description",
      "similarShape",
      "scoreTotal",
      "scoreComposition",
      "scoreColor",
      "scoreSharpness",
    ],
    properties: {
      isSkyPhoto: { type: "boolean" },
      cloudType: { type: "string", enum: [...cloudTypeNames, "none"] },
      cloudName: { type: "string" },
      confidence: { type: "number" },
      description: { type: "string" },
      similarShape: { type: "string" },
      scoreTotal: { type: "integer" },
      scoreComposition: { type: "integer" },
      scoreColor: { type: "integer" },
      scoreSharpness: { type: "integer" },
    },
  };
}

function parseImageDataUrl(value: string) {
  const match = value.match(/^data:(image\/[a-zA-Z0-9.+-]+);base64,(.+)$/s);
  if (!match) {
    return null;
  }

  return {
    mimeType: match[1],
    base64: match[2].replace(/\s/g, ""),
  };
}

async function readJsonSafely(response: Response): Promise<unknown> {
  const text = await response.text();
  if (!text) {
    return null;
  }

  try {
    return JSON.parse(text);
  } catch (_) {
    return text;
  }
}

function extractGeminiText(payload: unknown): string | null {
  if (!isRecord(payload)) {
    return null;
  }

  const outputText = payload.output_text;
  if (typeof outputText === "string" && outputText.trim().length > 0) {
    return outputText;
  }

  const outputTextCamelCase = payload.outputText;
  if (
    typeof outputTextCamelCase === "string" &&
    outputTextCamelCase.trim().length > 0
  ) {
    return outputTextCamelCase;
  }

  const steps = payload.steps;
  if (Array.isArray(steps)) {
    const texts: string[] = [];
    for (const step of steps) {
      if (!isRecord(step) || step.type !== "model_output") {
        continue;
      }
      const content = step.content;
      if (!Array.isArray(content)) {
        continue;
      }
      for (const block of content) {
        if (isRecord(block) && block.type === "text" && typeof block.text === "string") {
          texts.push(block.text);
        }
      }
    }
    const joined = texts.join("\n").trim();
    if (joined.length > 0) {
      return joined;
    }
  }

  const candidates = payload.candidates;
  if (!Array.isArray(candidates) || candidates.length === 0) {
    return null;
  }

  const first = candidates[0];
  if (!isRecord(first) || !isRecord(first.content)) {
    return null;
  }

  const parts = first.content.parts;
  if (!Array.isArray(parts)) {
    return null;
  }

  for (const part of parts) {
    if (isRecord(part) && typeof part.text === "string") {
      return part.text;
    }
  }

  return null;
}

function parseJsonText(text: string): GeminiSkyAnalysis | null {
  const trimmed = text.trim();
  const unfenced = trimmed
    .replace(/^```(?:json)?\s*/i, "")
    .replace(/\s*```$/i, "");

  try {
    const parsed = JSON.parse(unfenced);
    return isRecord(parsed) ? parsed : null;
  } catch (_) {
    return null;
  }
}

function normalizeAnalysis(raw: GeminiSkyAnalysis): SkyAnalysisResponse {
  const rawCloudType = readString(raw.cloudType);
  const isAllowedType = cloudTypeNames.includes(rawCloudType as CloudTypeName);
  const isSkyPhoto = readBoolean(raw.isSkyPhoto) && isAllowedType;
  const cloudType = isSkyPhoto ? (rawCloudType as CloudTypeName) : null;
  const scoreComposition = isSkyPhoto ? clampInt(raw.scoreComposition, 0, 100) : 0;
  const scoreColor = isSkyPhoto ? clampInt(raw.scoreColor, 0, 100) : 0;
  const scoreSharpness = isSkyPhoto ? clampInt(raw.scoreSharpness, 0, 100) : 0;
  const scoreTotal = isSkyPhoto
    ? weightedTotalScore({
      composition: scoreComposition,
      color: scoreColor,
      sharpness: scoreSharpness,
    })
    : 0;

  return {
    isSkyPhoto,
    cloudType,
    cloudName: isSkyPhoto ? readString(raw.cloudName) : "",
    confidence: isSkyPhoto ? clampNumber(raw.confidence, 0, 1) : 0,
    description: readString(raw.description),
    similarShape: normalizeOptionalString(raw.similarShape),
    scoreTotal,
    scoreComposition,
    scoreColor,
    scoreSharpness,
  };
}

function weightedTotalScore(scores: {
  composition: number;
  color: number;
  sharpness: number;
}): number {
  return clampInt(
    scores.composition * 0.35 +
      scores.color * 0.35 +
      scores.sharpness * 0.30,
    0,
    100,
  );
}

function sanitizeGeminiError(value: unknown) {
  if (isRecord(value) && isRecord(value.error)) {
    return {
      code: value.error.code,
      message: value.error.message,
      status: value.error.status,
    };
  }

  return typeof value === "string" ? value.slice(0, 500) : value;
}

function jsonResponse(body: unknown, status: number) {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      ...corsHeaders,
      "Content-Type": "application/json; charset=utf-8",
    },
  });
}

function readString(value: unknown): string {
  return typeof value === "string" ? value.trim() : "";
}

function readBoolean(value: unknown): boolean {
  return value === true;
}

function normalizeOptionalString(value: unknown): string | null {
  const text = readString(value);
  return text.length === 0 ? null : text;
}

function clampInt(value: unknown, min: number, max: number): number {
  return Math.round(clampNumber(value, min, max));
}

function clampNumber(value: unknown, min: number, max: number): number {
  const number = typeof value === "number" ? value : Number(value);
  if (!Number.isFinite(number)) {
    return min;
  }
  return Math.min(max, Math.max(min, number));
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}
