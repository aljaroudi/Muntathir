import { generateText } from "ai";
import { createGoogleGenerativeAI } from "@ai-sdk/google";

export const model = "gemini-flash-lite-latest";

/** What the editor sends when a word-meaning note is opened. */
export type DefineRequest = {
  title: string;
  authors: string[];
  language: string;
  phrase: string;
  /** The verse lines around the phrase, so the model sees how the word is used. */
  context: string;
  /** Meaning notes already written for this poem: the house style to match. */
  examples: { phrase: string; body: string }[];
};

const system = `You write word-meaning notes for an annotated poetry reader.
Each note glosses one word or short phrase as it is used in that line: what it means here, in a sentence or less.
Write in the same language as the poem. Match the length, tone and form of the example notes exactly.
Use plain prose, without quotation marks, markdown, transliteration or commentary on the poem as a whole.
If the phrase is dialect or archaic, give the ordinary meaning, then the sense intended in the line if it differs.`;

export function prompt(request: DefineRequest) {
  const lines = [
    `Poem: ${request.title || "(untitled)"}`,
    request.authors.length ? `Poet: ${request.authors.join("، ")}` : "",
    `Language: ${request.language}`,
    "",
  ];
  if (request.examples.length) {
    lines.push("Existing notes in this poem:");
    for (const e of request.examples) lines.push(`- ${e.phrase} → ${e.body}`);
    lines.push("");
  }
  lines.push("Lines:", request.context.trim(), "", `Gloss this phrase: ${request.phrase.trim()}`);
  return lines.filter((line, i) => line || lines[i - 1]).join("\n");
}

/** Cleans up the few ways models wrap an otherwise good answer. */
export function tidy(text: string, phrase: string) {
  let body = text
    .trim()
    .replace(/^["“«]|["”»]$/g, "")
    .trim();
  const arrow = phrase.trim() + " →";
  if (body.startsWith(arrow)) body = body.slice(arrow.length).trim();
  return body.replace(/\s*\n+\s*/g, " ");
}

export async function define(request: DefineRequest, apiKey: string) {
  const google = createGoogleGenerativeAI({ apiKey });
  const { text } = await generateText({
    model: google(model),
    system,
    prompt: prompt(request),
    temperature: 0.2,
    maxOutputTokens: 400,
    providerOptions: { google: { thinkingConfig: { thinkingLevel: "low" } } },
    abortSignal: AbortSignal.timeout(20_000),
  });
  return tidy(text, request.phrase);
}
