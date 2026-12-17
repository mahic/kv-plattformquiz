import { Window } from "happy-dom";

const window = new Window({ url: "http://localhost/" });

// Keep Bun's fetch, Response and AbortSignal for request-contract tests.
for (const key of [
  "window",
  "document",
  "navigator",
  "HTMLElement",
  "Element",
  "Document",
  "DocumentFragment",
  "ShadowRoot",
  "HTMLAnchorElement",
  "HTMLButtonElement",
  "HTMLDialogElement",
  "HTMLFieldSetElement",
  "HTMLInputElement",
  "HTMLLabelElement",
  "HTMLOptGroupElement",
  "HTMLOptionElement",
  "HTMLSelectElement",
  "HTMLTextAreaElement",
  "Node",
  "CSS",
  "CSSStyleSheet",
  "Event",
  "CustomEvent",
  "MutationObserver",
  "customElements",
  "getComputedStyle",
] as const) {
  Object.defineProperty(globalThis, key, {
    configurable: true,
    value: key === "window" ? window : window[key],
    writable: true,
  });
}

Object.assign(globalThis, { IS_REACT_ACT_ENVIRONMENT: true });
