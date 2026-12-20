import type { SVGProps } from "react";

type IconProps = SVGProps<SVGSVGElement>;

function IconBase({ children, ...rest }: IconProps) {
  return (
    <svg
      width="18"
      height="18"
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      strokeWidth="1.75"
      strokeLinecap="round"
      strokeLinejoin="round"
      aria-hidden="true"
      {...rest}
    >
      {children}
    </svg>
  );
}

export function HomeIcon(props: IconProps) {
  return (
    <IconBase {...props}>
      <path d="M3 10.5 12 3l9 7.5" />
      <path d="M5.5 9.5V20a1 1 0 0 0 1 1h4v-6h3v6h4a1 1 0 0 0 1-1V9.5" />
    </IconBase>
  );
}

export function BookIcon(props: IconProps) {
  return (
    <IconBase {...props}>
      <path d="M4 5.5A2.5 2.5 0 0 1 6.5 3H20v16H6.5A2.5 2.5 0 0 0 4 21.5V5.5Z" />
      <path d="M8 7h8" />
      <path d="M8 11h6" />
    </IconBase>
  );
}

export function ClipboardIcon(props: IconProps) {
  return (
    <IconBase {...props}>
      <rect x="5" y="4" width="14" height="17" rx="2.5" />
      <path d="M9 4V2.5h6V4" />
      <path d="M9 11h6" />
      <path d="M9 15h4" />
    </IconBase>
  );
}

export function CalendarCheckIcon(props: IconProps) {
  return (
    <IconBase {...props}>
      <rect x="3" y="5" width="18" height="16" rx="2.5" />
      <path d="M16 3v4M8 3v4M3 10h18" />
      <path d="m9 15 2 2 4-4" />
    </IconBase>
  );
}

export function UsersIcon(props: IconProps) {
  return (
    <IconBase {...props}>
      <circle cx="9" cy="8.5" r="3.5" />
      <path d="M2.5 19.5c.8-3 3.4-5 6.5-5s5.7 2 6.5 5" />
      <path d="M16.5 6.5a3 3 0 0 1 0 5.5" />
      <path d="M18 14.8c2 .6 3.2 2.2 3.7 4.7" />
    </IconBase>
  );
}

export function ShieldCheckIcon(props: IconProps) {
  return (
    <IconBase {...props}>
      <path d="M12 3 5 6v6c0 4.5 3 7.8 7 9 4-1.2 7-4.5 7-9V6l-7-3Z" />
      <path d="m9.2 12 2 2 3.8-4" />
    </IconBase>
  );
}

export function CompassIcon(props: IconProps) {
  return (
    <IconBase {...props}>
      <circle cx="12" cy="12" r="9" />
      <polygon points="15.5 8.5 13.5 13.5 8.5 15.5 10.5 10.5 15.5 8.5" />
    </IconBase>
  );
}

export function UserIcon(props: IconProps) {
  return (
    <IconBase {...props}>
      <circle cx="12" cy="8" r="4" />
      <path d="M4.5 20c1-3.5 3.8-5.5 7.5-5.5s6.5 2 7.5 5.5" />
    </IconBase>
  );
}

export function SparklesIcon(props: IconProps) {
  return (
    <IconBase {...props}>
      <path d="M12 3 13.8 8.2 19 10l-5.2 1.8L12 17l-1.8-5.2L5 10l5.2-1.8L12 3Z" />
      <path d="M19 16l.8 2.2L22 19l-2.2.8L19 22l-.8-2.2L16 19l2.2-.8L19 16Z" />
    </IconBase>
  );
}

export function AwardIcon(props: IconProps) {
  return (
    <IconBase {...props}>
      <circle cx="12" cy="8.5" r="5" />
      <path d="M9 13 7.5 21l4.5-2.5L16.5 21 15 13" />
    </IconBase>
  );
}

export function LogOutIcon(props: IconProps) {
  return (
    <IconBase {...props}>
      <path d="M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4" />
      <path d="M16 17l5-5-5-5" />
      <path d="M21 12H9" />
    </IconBase>
  );
}

export function MenuIcon(props: IconProps) {
  return (
    <IconBase {...props}>
      <path d="M4 7h16M4 12h16M4 17h16" />
    </IconBase>
  );
}

export function CloseIcon(props: IconProps) {
  return (
    <IconBase {...props}>
      <path d="M6 6l12 12M18 6 6 18" />
    </IconBase>
  );
}

export function LockIcon(props: IconProps) {
  return (
    <IconBase {...props}>
      <rect x="4" y="11" width="16" height="10" rx="2.5" />
      <path d="M8 11V7.5a4 4 0 0 1 8 0V11" />
    </IconBase>
  );
}

export function AlertCircleIcon(props: IconProps) {
  return (
    <IconBase {...props}>
      <circle cx="12" cy="12" r="9" />
      <path d="M12 8v4.5" />
      <circle cx="12" cy="16.2" r="0.6" fill="currentColor" />
    </IconBase>
  );
}

export function ArrowRightIcon(props: IconProps) {
  return (
    <IconBase {...props}>
      <path d="M5 12h14" />
      <path d="m13 6 6 6-6 6" />
    </IconBase>
  );
}

export function ArrowUpRightIcon(props: IconProps) {
  return (
    <IconBase {...props}>
      <path d="M7 17 17 7" />
      <path d="M9 7h8v8" />
    </IconBase>
  );
}

export function ArrowLeftIcon(props: IconProps) {
  return (
    <IconBase {...props}>
      <path d="M19 12H5" />
      <path d="m11 18-6-6 6-6" />
    </IconBase>
  );
}

export function OrbitIcon(props: IconProps) {
  return (
    <svg
      xmlns="http://www.w3.org/2000/svg"
      width="18"
      height="18"
      viewBox="0 0 256 256"
      fill="currentColor"
      aria-hidden="true"
      focusable="false"
      {...props}
    >
      <path d="M249.24365,58c-6.39551-11.07666-23.34765-21.39941-67.501-9.509A95.957,95.957,0,0,0,32,128c0,2.29175.08594,4.56348.24512,6.81543C-.10254,167.09155.36328,186.92676,6.75635,198c6.438,11.15039,19.36084,14.74023,33.33349,14.74023a123.07143,123.07143,0,0,0,26.2959-3.28125c2.56641-.57592,5.19824-1.24169,7.8628-1.95581A95.95712,95.95712,0,0,0,224,128c0-2.29517-.08643-4.57031-.24561-6.82544,1.94092-1.94141,3.82422-3.87866,5.59815-5.80444C244.21826,99.22949,259.73633,76.1748,249.24365,58ZM128,56a72.11058,72.11058,0,0,1,70.25244,56.28882c-15.25439,13.67163-34.65576,27.491-56.25244,39.95923C120.41553,164.71,98.75879,174.59888,79.30029,180.97437A71.96032,71.96032,0,0,1,128,56ZM27.541,186c-1.02149-1.769.65478-9.644,11.19433-22.67383A96.0311,96.0311,0,0,0,52.834,187.64575C34.75635,190.53247,28.21484,187.1665,27.541,186ZM128,200a71.72235,71.72235,0,0,1-21.8291-3.39233A393.35923,393.35923,0,0,0,154,173.0332a393.41345,393.41345,0,0,0,44.32373-29.6289A72.11331,72.11331,0,0,1,128,200ZM217.27051,92.68774a96.03885,96.03885,0,0,0-14.09522-24.322C219.76465,65.74,227.43652,68.23,228.459,70,229.13232,71.16626,228.77881,78.50146,217.27051,92.68774Z" />
    </svg>
  );
}

export function LayersIcon(props: IconProps) {
  return (
    <IconBase {...props}>
      <polygon points="12 3 3 7.5 12 12 21 7.5 12 3" />
      <path d="m3 12 9 4.5 9-4.5" />
      <path d="m3 16.5 9 4.5 9-4.5" />
    </IconBase>
  );
}

export function SunIcon(props: IconProps) {
  return (
    <IconBase {...props}>
      <circle cx="12" cy="12" r="4" />
      <path d="M12 2v2.2" />
      <path d="M12 19.8V22" />
      <path d="m4.93 4.93 1.56 1.56" />
      <path d="m17.51 17.51 1.56 1.56" />
      <path d="M2 12h2.2" />
      <path d="M19.8 12H22" />
      <path d="m6.49 17.51-1.56 1.56" />
      <path d="m19.07 4.93-1.56 1.56" />
    </IconBase>
  );
}

export function MoonIcon(props: IconProps) {
  return (
    <IconBase {...props}>
      <path d="M20.5 14.5A8.5 8.5 0 1 1 9.5 3.5a6.7 6.7 0 0 0 11 11Z" />
    </IconBase>
  );
}
