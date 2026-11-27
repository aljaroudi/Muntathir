import { activeMark, marks, voices } from "./document.ts";
import { anchor, type Draft } from "./composer.ts";
import type { EditorView } from "@codemirror/view";
import type { Edition, Person, Poem } from "../poem.ts";

export type Cursor = Partial<Draft> & {
  editionIndex?: number;
  selection?: number[];
  runIndex?: number;
  editing?: string;
  openPanel?: boolean;
  pending?: Record<number, Draft>;
};
/** A poem file, or a draft with the editing session around it. */
export type DocumentFile =
  Poem | { poem: Poem; cursor?: Cursor; source?: string; baseline?: string };
export type LibraryPoem = { id: string; title: string; authors: string[] };
export type Figure = {
  id: string;
  verified: boolean;
  display_names: Record<string, string>;
  names?: Record<string, Record<string, string | string[]>>;
};

/** The open poem and the editing session around it. */
export const app = {
  /** Verified Figures. */
  figures: [] as Figure[],
  verified: new Set<string>(),
  poem: undefined as unknown as Poem,
  index: 0,
  view: undefined as unknown as EditorView,
  states: new Map<Edition, EditorView["state"]>(),
  pending: {} as Record<number, Draft>,
  moving: false,
  focusedNote: undefined as string | undefined,
  saved: true,
  /** The shared/literature file this poem came from, if any. */
  source: undefined as string | undefined,
  /** The poem as last opened or saved, to tell whether it has unsaved changes. */
  baseline: "",
  library: [] as LibraryPoem[],
};

/** People offered in the pickers, by display name. */
export const choices = new Map<string, Person>();

/** Other names to search a picker choice by. */
export const aliases = new Map<string, string[]>();

export const edition = () => app.poem.editions[app.index]!;
export const all = () => app.view.state.field(marks);
export const parts = () => app.view.state.field(voices);
export const range = () => app.view.state.selection.main;
export const draft = () => app.pending[app.index];
export const composerOpen = () => Boolean(app.view.state.field(anchor)?.open);
export const active = () => activeMark(all(), range().from, range().to, app.focusedNote);
