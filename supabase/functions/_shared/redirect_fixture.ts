/** Model Fetch redirect handling without sending a request to either origin. */
export function redirectFixture(
  status: 307 | 308,
  matches: (url: URL) => boolean,
  fallback: typeof fetch,
) {
  const attempts: string[] = [];
  const requests: Request[] = [];
  const location = "https://unintended.invalid/redirect";
  const transport: typeof fetch = async (input, init) => {
    const url = new URL(input instanceof Request ? input.url : String(input));
    if (!matches(url)) return await fallback(input, init);
    const request = new Request(input, init);
    requests.push(request);
    attempts.push(request.url);
    if (request.redirect === "error") throw new TypeError("Redirect refused");
    if (request.redirect === "follow") attempts.push(location);
    return Response.redirect(location, status);
  };
  function originalRequest() {
    if (
      requests.length !== 1 || attempts.length !== 1 ||
      requests[0].redirect !== "error"
    ) {
      throw new Error(`Expected only the original request, got ${attempts}`);
    }
    return requests[0];
  }
  return { transport, originalRequest };
}
