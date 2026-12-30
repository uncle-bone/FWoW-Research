/** Pages of the knowledge base, read as text (vite.config.ts). */
declare module '*.md' {
  const text: string;
  export default text;
}
