/** Back to the report's list of bosses and pulls. Sits before a page's title, also while the page loads. */
export function BackToFights({ code }: { code: string }) {
  return (
    <a className="back-link" href={`#/report/${code}`} title="Back to fight selection" aria-label="Back to fight selection">
      <svg viewBox="0 0 16 16" aria-hidden="true"><path d="M13.5 8h-11M7 3.5 2.5 8 7 12.5" /></svg>
    </a>
  );
}
