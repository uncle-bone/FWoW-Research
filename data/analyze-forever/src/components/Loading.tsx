/** A spinner with a line of text, shown where the content will appear. */
export function Loading({ children }: { children: string }) {
  return <div className="loading" role="status"><span className="spinner" aria-hidden="true" />{children}</div>;
}
