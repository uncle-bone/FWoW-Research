import type { SeasonId } from './calendar';
import type { Look } from './parts';
import { backToSchool, halloween, oktoberfest, thanksgiving } from './autumn';
import { christmas } from './christmas';
import { aprilFools, easter, eid, mayDay, mothersDay, ramadan, stPatricks } from './spring';
import { august20, midsummer } from './summer';
import { lunarNewYear, newYear, valentines } from './winter';

export const LOOKS: Record<SeasonId, Look> = {
  'new-year': newYear, 'lunar-new-year': lunarNewYear, valentines, ramadan, 'eid-al-fitr': eid, 'st-patricks': stPatricks, 'april-fools': aprilFools,
  easter, 'may-day': mayDay, 'mothers-day': mothersDay, midsummer, 'hungary-august-20': august20, 'back-to-school': backToSchool, oktoberfest, halloween, thanksgiving, christmas,
};
export { LogoArt, SceneArt, SeasonButton } from './parts';
export { Overlay } from './Overlay';
