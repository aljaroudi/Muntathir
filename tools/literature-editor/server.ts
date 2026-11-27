import { readdir } from "node:fs/promises";
import { validate } from "./poem.js";

const root = import.meta.dir + "/../..";
// Every *.poem.json here ships in the iOS, macOS and Android apps.
const library = root + "/shared/literature";
const figuresFile = root + "/shared/figures/figures.json";
const fileName = /^[a-z0-9]+(-[a-z0-9]+)*$/;

const bundle = await Bun.build({
  entrypoints: [import.meta.dir + "/editor.ts"],
  target: "browser",
});
if (!bundle.success)
  throw new AggregateError(bundle.logs, "Could not build literature editor");

async function verifiedFigures() {
  const { people } = await Bun.file(figuresFile).json();
  return new Set<string>(
    people.filter((p: { verified: boolean }) => p.verified).map((p: { id: string }) => p.id),
  );
}
const poemFile = (id: string) => Bun.file(library + "/" + id + ".poem.json");
const problem = (message: string, status = 400) => Response.json({ error: message }, { status });

const server = Bun.serve({
  hostname: "127.0.0.1",
  port: Number(Bun.env.LITERATURE_EDITOR_PORT ?? 4189),
  routes: {
    "/": Bun.file(import.meta.dir + "/index.html"),
    "/editor.js": new Response(bundle.outputs[0], {
      headers: { "Content-Type": "text/javascript" },
    }),
    "/editor.css": Bun.file(import.meta.dir + "/editor.css"),
    "/figures.json": Bun.file(figuresFile),
    // The reader's Arabic font in the apps (not the Quran font).
    "/fonts/Lateef-Light.ttf": Bun.file(root + "/apple/Muntathir/Resources/Lateef-Light.ttf"),
    "/fonts/Lateef-Regular.ttf": Bun.file(root + "/apple/Muntathir/Resources/Lateef-Regular.ttf"),
    "/api/poems": async () => {
      const names = (await readdir(library)).filter((n) => n.endsWith(".poem.json")).sort();
      const poems = await Promise.all(
        names.map(async (name) => {
          const poem = await Bun.file(library + "/" + name).json();
          return { id: name.slice(0, -".poem.json".length), title: poem.title };
        }),
      );
      return Response.json(poems);
    },
    "/api/poems/:id": {
      async GET(req) {
        const file = poemFile(req.params.id);
        if (!fileName.test(req.params.id) || !(await file.exists()))
          return problem("No poem named " + req.params.id + ".", 404);
        return new Response(file, { headers: { "Content-Type": "application/json" } });
      },
      async PUT(req) {
        const { id } = req.params;
        if (!fileName.test(id))
          return problem("Use lowercase letters, digits and hyphens for the file name.");
        try {
          const poem = await req.json();
          if (poem.id !== id) return problem("The poem ID must match its file name.");
          validate(poem, true, await verifiedFigures());
          await Bun.write(poemFile(id), JSON.stringify(poem, null, 2) + "\n");
          return Response.json({ saved: "shared/literature/" + id + ".poem.json" });
        } catch (e) {
          return problem(e instanceof Error ? e.message : String(e));
        }
      },
    },
  },
});

console.log(`Literature editor: ${server.url}`);
if (process.platform === "darwin" && process.stdout.isTTY) {
  Bun.spawn(["open", server.url.href]);
}
