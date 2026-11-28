/** Keep credentials and request bodies on the configured endpoint. */
export const fetchWithoutRedirects: typeof fetch = (input, init) =>
  fetch(input, { ...init, redirect: "error" });
