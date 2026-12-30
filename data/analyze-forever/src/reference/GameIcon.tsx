import { useState } from 'react';
import { iconUrl } from '../wcl/api';

export function GameIcon({ icon, src }: { icon?: string; src?: string }) {
  const primary = src ?? iconUrl(icon);
  const [failed, setFailed] = useState<{ primary: string; attempt: number }>();
  const attempt = failed?.primary === primary ? failed.attempt : 0;
  const image = attempt === 0 ? primary : iconUrl();
  return attempt < 2 ? <img className="ref-icon" src={image} alt="" onError={() => setFailed({ primary, attempt: attempt + 1 })} /> :
    <span className="ref-icon ref-icon-empty" aria-hidden="true">?</span>;
}
