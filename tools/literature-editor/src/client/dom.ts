import { label } from "./keys.ts";

export const el = (id: string) => document.getElementById(id)!;

export const input = (id: string) => el(id) as HTMLInputElement;

export const category = el("category") as HTMLSelectElement;

export const authors = el("authors") as HTMLTextAreaElement;

export const reciters = el("reciters") as HTMLTextAreaElement;

export const description = el("description") as HTMLTextAreaElement;

export const details = el("details");

export const cheatsheet = el("cheatsheet") as HTMLDialogElement;

export const k = (key: string) => label(key);
