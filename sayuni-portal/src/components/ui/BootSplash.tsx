/**
 * <BootSplash /> — the first thing the portal paints.
 *
 * WHY IT EXISTS
 * -------------
 * `AuthModal` is the only pre-login screen and it is a bare full-screen panel,
 * so a cold load looked like a white flash into a login form. Worse, the
 * "auth restoring" state in `App.tsx` was a single line of grey text —
 * the app had no *arrival*.
 *
 * This draws the church mark over the silk while Firebase restores the
 * session, then dissolves. It also mounts the silk for the sign-in screen
 * underneath, so the transition from splash to login is a fade, not a swap.
 *
 * Deliberately static content: no spinner that claims progress the app cannot
 * measure, just a sweeping rule and the mark. It disappears after ~1.4s
 * whether or not auth has answered, so a slow network never traps the user
 * behind a splash.
 */
import Silk from './Silk';

interface BootSplashProps {
  /** Institute name, already localised by the caller. */
  title: string;
  /** One line under the title. */
  subtitle: string;
  /** Initials shown in the mark (e.g. "ZJ"). */
  initials: string;
}

export function BootSplash({ title, subtitle, initials }: BootSplashProps) {
  return (
    <>
      <div className="silk-stage" aria-hidden="true">
        <Silk
          color="#0d2f6b"
          sheenColor="#c59b27"
          speed={3}
          scale={1.1}
          depth={0.6}
          sheen={0.55}
          glow={0.35}
          noiseIntensity={1.8}
          fade={0.35}
          intro
        />
        <div className="silk-grain" />
        <div className="silk-vignette" />
      </div>
      <div className="boot-splash" role="status" aria-live="polite">
        <div className="boot-splash-inner">
          <div className="boot-mark">{initials}</div>
          <div className="boot-word">{title}</div>
          <div className="boot-bar" />
          <div className="boot-sub">{subtitle}</div>
        </div>
      </div>
    </>
  );
}

export default BootSplash;
