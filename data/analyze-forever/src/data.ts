import type { Fight, FightData, Report } from './types';
import { loadFight, loadReport } from './wcl/api';

export { refreshReport, reportLoadedAt } from './wcl/api';

export const getReport = loadReport;

export function getFight(report: Report, fight: Fight, onProgress?: (msg: string) => void): Promise<FightData> {
  return loadFight(report, fight, onProgress);
}

/** Tiny hook-free async state helper used by the pages. */
export type Async<T> = { status: 'loading'; msg?: string } | { status: 'error'; error: string } | { status: 'ok'; value: T };
