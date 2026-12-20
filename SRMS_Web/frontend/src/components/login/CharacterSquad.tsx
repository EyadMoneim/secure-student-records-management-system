import { useEffect, useRef, useState } from "react";

export type CharacterMood =
  | "normal"
  | "password-hide"
  | "password-peek"
  | "celebrate";

interface CharacterSquadProps {
  mood: CharacterMood;
}

type CharacterId = "purple" | "yellow" | "coral" | "mint" | "pink" | "blue";

interface EyeSpec {
  id: string;
  charId: CharacterId;
  cx: number;
  cy: number;
  r: number;
  pupilR: number;
  maxOffset: number;
}

const VIEWBOX_W = 560;
const VIEWBOX_H = 440;

const EYE_SPECS: readonly EyeSpec[] = [
  // Purple (tall left)
  { id: "purple-l", charId: "purple", cx: 120, cy: 171, r: 20, pupilR: 8.2, maxOffset: 9.2 },
  { id: "purple-r", charId: "purple", cx: 162, cy: 160, r: 21, pupilR: 8.6, maxOffset: 9.8 },
  // Yellow (large center-back)
  { id: "yellow-l", charId: "yellow", cx: 238, cy: 221, r: 21, pupilR: 8.6, maxOffset: 9.8 },
  { id: "yellow-r", charId: "yellow", cx: 285, cy: 212, r: 22, pupilR: 9.0, maxOffset: 10.2 },
  // Coral/Red (upper-right wavy)
  { id: "coral-l", charId: "coral", cx: 374, cy: 164, r: 19.5, pupilR: 8.0, maxOffset: 8.8 },
  { id: "coral-r", charId: "coral", cx: 416, cy: 180, r: 20.5, pupilR: 8.4, maxOffset: 9.2 },
  // Mint (lower-left fluffy cloud)
  { id: "mint-l", charId: "mint", cx: 145, cy: 312, r: 18, pupilR: 7.6, maxOffset: 8.2 },
  { id: "mint-r", charId: "mint", cx: 185, cy: 304, r: 19, pupilR: 8.0, maxOffset: 8.6 },
  // Pink (lower-right arch)
  { id: "pink-l", charId: "pink", cx: 386, cy: 310, r: 17.5, pupilR: 7.4, maxOffset: 8.0 },
  { id: "pink-r", charId: "pink", cx: 425, cy: 306, r: 18.5, pupilR: 7.8, maxOffset: 8.4 },
  // Blue (bottom-center special peeker)
  { id: "blue-l", charId: "blue", cx: 262, cy: 325, r: 16.5, pupilR: 7.2, maxOffset: 7.4 },
  { id: "blue-r", charId: "blue", cx: 300, cy: 320, r: 17.5, pupilR: 7.5, maxOffset: 7.8 },
] as const;

const CHARACTER_IDS: readonly CharacterId[] = [
  "purple",
  "yellow",
  "coral",
  "mint",
  "pink",
  "blue",
];

function getInitialPupilState() {
  const state: Record<string, { x: number; y: number }> = {};
  for (const eye of EYE_SPECS) {
    state[eye.id] = { x: 0, y: 0 };
  }
  return state;
}

export function CharacterSquad({ mood }: CharacterSquadProps) {
  const svgRef = useRef<SVGSVGElement | null>(null);
  const pupilRefs = useRef<Record<string, SVGGElement | null>>({});
  const moodRef = useRef<CharacterMood>(mood);
  const pointerRef = useRef<{ x: number; y: number; active: boolean }>({
    x: 0,
    y: 0,
    active: false,
  });
  const currentPupilsRef = useRef<Record<string, { x: number; y: number }>>(
    getInitialPupilState()
  );

  const [blinking, setBlinking] = useState<Record<CharacterId, boolean>>({
    purple: false,
    yellow: false,
    coral: false,
    mint: false,
    pink: false,
    blue: false,
  });

  useEffect(() => {
    moodRef.current = mood;
  }, [mood]);

  // Natural staggered blinking for each character in normal state
  useEffect(() => {
    const reducedMotionQuery = window.matchMedia(
      "(prefers-reduced-motion: reduce)"
    );
    if (reducedMotionQuery.matches) {
      return;
    }

    const timers: number[] = [];
    let cancelled = false;

    const scheduleBlink = (charId: CharacterId, initialDelay: number) => {
      const waitTimer = window.setTimeout(() => {
        if (cancelled) return;

        if (moodRef.current === "normal") {
          setBlinking((prev) => ({ ...prev, [charId]: true }));
          const openTimer = window.setTimeout(() => {
            if (cancelled) return;
            setBlinking((prev) => ({ ...prev, [charId]: false }));

            // Occasional quick double-blink (~18% chance)
            if (Math.random() < 0.18 && moodRef.current === "normal") {
              const secondBlinkWait = window.setTimeout(() => {
                if (cancelled || moodRef.current !== "normal") return;
                setBlinking((prev) => ({ ...prev, [charId]: true }));
                const secondOpen = window.setTimeout(() => {
                  if (cancelled) return;
                  setBlinking((prev) => ({ ...prev, [charId]: false }));
                }, 125);
                timers.push(secondOpen);
              }, 110);
              timers.push(secondBlinkWait);
            }
          }, 135);
          timers.push(openTimer);
        }

        const nextDelay = 2800 + Math.random() * 3800;
        scheduleBlink(charId, nextDelay);
      }, initialDelay);
      timers.push(waitTimer);
    };

    CHARACTER_IDS.forEach((charId, idx) => {
      scheduleBlink(charId, 1100 + idx * 650 + Math.random() * 900);
    });

    return () => {
      cancelled = true;
      for (const timer of timers) {
        window.clearTimeout(timer);
      }
    };
  }, []);

  // Smooth interpolated pupil tracking (60fps rAF, zero React re-renders per frame)
  useEffect(() => {
    const reducedMotionQuery = window.matchMedia(
      "(prefers-reduced-motion: reduce)"
    );

    const handlePointerMove = (event: PointerEvent) => {
      if (event.pointerType === "touch") {
        return;
      }
      pointerRef.current = {
        x: event.clientX,
        y: event.clientY,
        active: true,
      };
    };

    const handlePointerLeave = () => {
      pointerRef.current.active = false;
    };

    window.addEventListener("pointermove", handlePointerMove, { passive: true });
    document.addEventListener("mouseleave", handlePointerLeave);

    let rafId = 0;
    let lastTime = performance.now();

    const tick = (now: number) => {
      const dt = Math.min((now - lastTime) / 1000, 0.05);
      lastTime = now;

      const svg = svgRef.current;
      const rect = svg?.getBoundingClientRect();
      const activeMood = moodRef.current;
      const isReduced = reducedMotionQuery.matches;
      const alpha = isReduced ? 1 : 1 - Math.exp(-11 * dt);

      for (const eye of EYE_SPECS) {
        let targetX = 0;
        let targetY = 0;

        if (activeMood === "password-peek" && eye.charId === "blue") {
          // Blue character sneakily peeks right & slightly up toward the password input
          targetX = eye.maxOffset * 0.94;
          targetY = -eye.maxOffset * 0.22;
        } else if (
          activeMood === "normal" &&
          !isReduced &&
          pointerRef.current.active &&
          rect &&
          rect.width > 0 &&
          rect.height > 0
        ) {
          const eyeScreenX = rect.left + (eye.cx / VIEWBOX_W) * rect.width;
          const eyeScreenY = rect.top + (eye.cy / VIEWBOX_H) * rect.height;
          const dx = pointerRef.current.x - eyeScreenX;
          const dy = pointerRef.current.y - eyeScreenY;
          const dist = Math.hypot(dx, dy);

          if (dist > 0.5) {
            // Smooth saturation curve so near-eye cursor motion feels natural and never jitters
            const magnitude = Math.tanh(dist / 170) * eye.maxOffset;
            targetX = (dx / dist) * magnitude;
            targetY = (dy / dist) * magnitude;
          }
        } else if (activeMood === "normal") {
          // Subtle default attentive glance slightly upward-right when cursor hasn't moved yet
          targetX = eye.maxOffset * 0.24;
          targetY = -eye.maxOffset * 0.28;
        }

        const cur = currentPupilsRef.current[eye.id];
        cur.x += (targetX - cur.x) * alpha;
        cur.y += (targetY - cur.y) * alpha;

        const el = pupilRefs.current[eye.id];
        if (el) {
          el.setAttribute(
            "transform",
            `translate(${cur.x.toFixed(2)}, ${cur.y.toFixed(2)})`
          );
        }
      }

      rafId = window.requestAnimationFrame(tick);
    };

    rafId = window.requestAnimationFrame(tick);

    return () => {
      window.cancelAnimationFrame(rafId);
      window.removeEventListener("pointermove", handlePointerMove);
      document.removeEventListener("mouseleave", handlePointerLeave);
    };
  }, []);

  const getCharStateClass = (charId: CharacterId): string => {
    if (mood === "celebrate") {
      return "srms-char--celebrate";
    }
    if (mood === "password-hide") {
      return "srms-char--protective";
    }
    if (mood === "password-peek") {
      return charId === "blue" ? "srms-char--peeking" : "srms-char--protective";
    }
    return "srms-char--normal";
  };

  const isEyeClosed = (charId: CharacterId): boolean => {
    if (mood === "celebrate") return false;
    if (mood === "password-hide") return true;
    if (mood === "password-peek") return charId !== "blue";
    return blinking[charId];
  };

  const renderEye = (eye: EyeSpec) => {
    const closed = isEyeClosed(eye.charId);
    const happy = mood === "celebrate";
    const peeking = mood === "password-peek" && eye.charId === "blue";

    const lidHalf = eye.r * 0.64;
    const closedArcY = eye.cy + eye.r * 0.42;
    const happyArcY = eye.cy - eye.r * 0.56;

    return (
      <g key={eye.id} className="srms-eye-group">
        {/* Open eye sclera + independently animated pupil */}
        <g
          className="srms-eye-open"
          style={{
            opacity: closed || happy ? 0 : 1,
            transform: closed || happy ? "scaleY(0.12)" : "scaleY(1)",
            transformOrigin: `${eye.cx}px ${eye.cy}px`,
          }}
        >
          <circle cx={eye.cx} cy={eye.cy} r={eye.r} fill="#FFFFFF" />
          <g
            ref={(node) => {
              pupilRefs.current[eye.id] = node;
            }}
          >
            <circle cx={eye.cx} cy={eye.cy} r={eye.pupilR} fill="#181B26" />
          </g>
          {/* Mischievous slightly narrowed top brow/lid when Blue peeks */}
          {peeking && (
            <path
              d={
                eye.id === "blue-l"
                  ? `M ${eye.cx - eye.r - 1} ${eye.cy - eye.r + 3} Q ${eye.cx} ${eye.cy - eye.r + 8} ${eye.cx + eye.r + 1} ${eye.cy - eye.r + 5}`
                  : `M ${eye.cx - eye.r - 1} ${eye.cy - eye.r + 5} Q ${eye.cx} ${eye.cy - eye.r + 8} ${eye.cx + eye.r + 1} ${eye.cy - eye.r + 2}`
              }
              stroke="#143F7B"
              strokeWidth="3.6"
              strokeLinecap="round"
              fill="none"
            />
          )}
        </g>

        {/* Closed polite eye arc (blinking & password protective state) */}
        <path
          className="srms-eye-closed"
          d={`M ${eye.cx - lidHalf} ${eye.cy - 1} Q ${eye.cx} ${closedArcY} ${eye.cx + lidHalf} ${eye.cy - 1}`}
          fill="none"
          stroke="#1E2030"
          strokeWidth="4.2"
          strokeLinecap="round"
          style={{
            opacity: closed && !happy ? 1 : 0,
          }}
        />

        {/* Joyful happy crescent eye arc (auth success celebration) */}
        <path
          className="srms-eye-happy"
          d={`M ${eye.cx - lidHalf} ${eye.cy + 4} Q ${eye.cx} ${happyArcY} ${eye.cx + lidHalf} ${eye.cy + 4}`}
          fill="none"
          stroke="#1E2030"
          strokeWidth="4.4"
          strokeLinecap="round"
          style={{
            opacity: happy ? 1 : 0,
          }}
        />
      </g>
    );
  };

  const renderOpenToothMouth = (
    cx: number,
    cy: number,
    rx: number,
    ry: number,
    fill: string,
    charId: CharacterId
  ) => {
    const isProtective =
      mood === "password-hide" ||
      (mood === "password-peek" && charId !== "blue");
    const isPeeking = mood === "password-peek" && charId === "blue";
    const isHappy = mood === "celebrate";
    const clipId = `srms-mouth-clip-${charId}`;

    if (isHappy) {
      return (
        <g className="srms-mouth">
          <path
            d={`M ${cx - rx * 1.45} ${cy - 3} Q ${cx} ${cy + ry * 1.65} ${cx + rx * 1.45} ${cy - 3} Z`}
            fill={fill}
          />
          <rect
            x={cx - 4.5}
            y={cy - 3}
            width={9}
            height={5}
            rx={2}
            fill="#FFFFFF"
          />
        </g>
      );
    }

    if (isPeeking) {
      // Curious & slightly mischievous sideways smirk for Blue
      return (
        <g className="srms-mouth">
          <path
            d={`M ${cx - 10} ${cy + 1} Q ${cx + 2} ${cy + 9} ${cx + 13} ${cy - 4}`}
            fill="none"
            stroke={fill}
            strokeWidth="3.8"
            strokeLinecap="round"
          />
          <path
            d={`M ${cx + 10} ${cy - 6} Q ${cx + 14} ${cy - 5} ${cx + 15} ${cy - 1}`}
            fill="none"
            stroke={fill}
            strokeWidth="2.4"
            strokeLinecap="round"
          />
        </g>
      );
    }

    if (isProtective) {
      // Polite discreet closed mouth while turning away
      return (
        <path
          className="srms-mouth"
          d={`M ${cx - 8} ${cy + 1} Q ${cx} ${cy - 3} ${cx + 8} ${cy + 1}`}
          fill="none"
          stroke={fill}
          strokeWidth="3.4"
          strokeLinecap="round"
        />
      );
    }

    // Default signature open rounded mouth with cleanly clipped top tooth
    return (
      <g className="srms-mouth">
        <defs>
          <clipPath id={clipId}>
            <ellipse cx={cx} cy={cy} rx={rx} ry={ry} />
          </clipPath>
        </defs>
        <ellipse cx={cx} cy={cy} rx={rx} ry={ry} fill={fill} />
        <rect
          x={cx - 3.6}
          y={cy - ry - 1}
          width={7.2}
          height={6.8}
          rx={1.8}
          fill="#FFFFFF"
          clipPath={`url(#${clipId})`}
        />
      </g>
    );
  };

  const renderYellowMouth = () => {
    if (mood === "celebrate") {
      return (
        <path
          className="srms-mouth"
          d="M 244 246 Q 264 276 284 246 Z"
          fill="#2B2738"
        />
      );
    }
    if (mood === "password-hide" || mood === "password-peek") {
      return (
        <path
          className="srms-mouth"
          d="M 254 254 Q 263 250 272 254"
          fill="none"
          stroke="#2B2738"
          strokeWidth="4"
          strokeLinecap="round"
        />
      );
    }
    return (
      <path
        className="srms-mouth"
        d="M 250 250 Q 263 266 276 248"
        fill="none"
        stroke="#2B2738"
        strokeWidth="4.4"
        strokeLinecap="round"
      />
    );
  };

  const renderCheekBlush = (lx: number, rx: number, y: number) => {
    if (mood !== "celebrate") return null;
    return (
      <g className="srms-blush" aria-hidden="true">
        <ellipse cx={lx} cy={y} rx={8} ry={4.5} fill="#FF6B9D" opacity={0.42} />
        <ellipse cx={rx} cy={y} rx={8} ry={4.5} fill="#FF6B9D" opacity={0.42} />
      </g>
    );
  };

  return (
    <div
      className={`srms-squad srms-squad--${mood}`}
      data-character-mood={mood}
      aria-hidden="true"
    >
      <svg
        ref={svgRef}
        className="srms-squad-svg"
        viewBox={`0 0 ${VIEWBOX_W} ${VIEWBOX_H}`}
        role="img"
        aria-label="Interactive animated cartoon characters"
      >
        {/* Celebratory minimal sparkles on authentication success */}
        <g
          className={`srms-sparkles ${mood === "celebrate" ? "srms-sparkles--active" : ""}`}
        >
          <path
            d="M 88 68 L 92 78 L 102 82 L 92 86 L 88 96 L 84 86 L 74 82 L 84 78 Z"
            fill="#FCCB4C"
          />
          <path
            d="M 268 92 L 271 100 L 279 103 L 271 106 L 268 114 L 265 106 L 257 103 L 265 100 Z"
            fill="#5AE0C2"
          />
          <path
            d="M 464 78 L 468 88 L 478 92 L 468 96 L 464 106 L 460 96 L 450 92 L 460 88 Z"
            fill="#FA9AC8"
          />
          <circle cx="198" cy="84" r="5" fill="#9D7CF8" />
          <circle cx="348" cy="74" r="4.5" fill="#3391FA" />
          <circle cx="496" cy="144" r="4.5" fill="#F46774" />
        </g>

        {/* 1. PURPLE CHARACTER — tall rounded body on the left with two antennae */}
        <g
          className={`srms-char srms-char--purple ${getCharStateClass("purple")}`}
          style={{ transformOrigin: "132px 398px" }}
        >
          <g className="srms-char-motion">
            {/* Antennae */}
            <g className="srms-antennae">
              <line
                x1="108"
                y1="120"
                x2="88"
                y2="82"
                stroke="#9D7CF8"
                strokeWidth="12.5"
                strokeLinecap="round"
              />
              <line
                x1="136"
                y1="114"
                x2="132"
                y2="68"
                stroke="#9D7CF8"
                strokeWidth="12.5"
                strokeLinecap="round"
              />
            </g>
            {/* Tall rounded body */}
            <path
              d="M 78 388 L 78 164 C 78 122 103 102 132 102 C 161 102 186 122 186 164 L 186 398 L 90 398 C 82 398 78 394 78 388 Z"
              fill="#9D7CF8"
            />
            {/* Face */}
            <g className="srms-char-face">
              {renderEye(EYE_SPECS[0])}
              {renderEye(EYE_SPECS[1])}
              {renderCheekBlush(102, 174, 192)}
              {renderOpenToothMouth(145, 206, 12, 13, "#433172", "purple")}
            </g>
          </g>
        </g>

        {/* 2. CORAL / RED-PINK CHARACTER — wavy stacked body toward upper-right */}
        <g
          className={`srms-char srms-char--coral ${getCharStateClass("coral")}`}
          style={{ transformOrigin: "400px 330px" }}
        >
          <g className="srms-char-motion">
            {/* Smooth three-lobe stacked cartoon silhouette */}
            <ellipse
              cx="394"
              cy="164"
              rx="68"
              ry="50"
              transform="rotate(14 394 164)"
              fill="#F46774"
            />
            <ellipse
              cx="404"
              cy="224"
              rx="66"
              ry="44"
              transform="rotate(8 404 224)"
              fill="#F46774"
            />
            <ellipse
              cx="406"
              cy="276"
              rx="60"
              ry="42"
              transform="rotate(4 406 276)"
              fill="#F46774"
            />
            <g className="srms-char-face">
              {renderEye(EYE_SPECS[4])}
              {renderEye(EYE_SPECS[5])}
              {renderCheekBlush(356, 434, 198)}
              {renderOpenToothMouth(394, 212, 10, 11.2, "#73232F", "coral")}
            </g>
          </g>
        </g>

        {/* 3. YELLOW CHARACTER — large rounded body behind the central characters */}
        <g
          className={`srms-char srms-char--yellow ${getCharStateClass("yellow")}`}
          style={{ transformOrigin: "260px 398px" }}
        >
          <g className="srms-char-motion">
            <path
              d="M 176 398 L 176 268 C 176 196 206 164 261 164 C 316 164 345 196 345 268 L 345 398 Z"
              fill="#FCCB4C"
            />
            <g className="srms-char-face">
              {renderEye(EYE_SPECS[2])}
              {renderEye(EYE_SPECS[3])}
              {renderCheekBlush(216, 306, 244)}
              {renderYellowMouth()}
            </g>
          </g>
        </g>

        {/* 4. MINT / TURQUOISE CHARACTER — smaller fluffy cloud body toward lower-left */}
        <g
          className={`srms-char srms-char--mint ${getCharStateClass("mint")}`}
          style={{ transformOrigin: "164px 408px" }}
        >
          <g className="srms-char-motion">
            {/* Stubby legs */}
            <rect x="136" y="376" width="18" height="32" rx="3" fill="#5AE0C2" />
            <rect x="172" y="376" width="18" height="32" rx="3" fill="#5AE0C2" />
            {/* Fluffy cloud body */}
            <circle cx="163" cy="291" r="35" fill="#5AE0C2" />
            <circle cx="123" cy="316" r="35" fill="#5AE0C2" />
            <circle cx="201" cy="314" r="35" fill="#5AE0C2" />
            <circle cx="120" cy="353" r="33" fill="#5AE0C2" />
            <circle cx="195" cy="354" r="33" fill="#5AE0C2" />
            <circle cx="158" cy="348" r="40" fill="#5AE0C2" />
            {/* Face */}
            <g className="srms-char-face">
              {renderEye(EYE_SPECS[6])}
              {renderEye(EYE_SPECS[7])}
              {renderCheekBlush(128, 202, 336)}
              {renderOpenToothMouth(168, 344, 11, 12, "#1A5D4F", "mint")}
            </g>
          </g>
        </g>

        {/* 5. PINK CHARACTER — rounded arch body with legs toward lower-right */}
        <g
          className={`srms-char srms-char--pink ${getCharStateClass("pink")}`}
          style={{ transformOrigin: "409px 408px" }}
        >
          <g className="srms-char-motion">
            <path
              d="
                M 342 408
                L 342 326
                C 342 284, 368 264, 408 264
                C 448 264, 472 288, 476 332
                L 482 408
                L 432 408
                L 432 394
                C 432 380, 422 374, 412 374
                C 402 374, 394 380, 394 394
                L 394 408 Z
              "
              fill="#FA9AC8"
            />
            <g className="srms-char-face">
              {renderEye(EYE_SPECS[8])}
              {renderEye(EYE_SPECS[9])}
              {renderCheekBlush(368, 444, 336)}
              {renderOpenToothMouth(408, 348, 11.5, 12.2, "#6E2347", "pink")}
            </g>
          </g>
        </g>

        {/* 6. BLUE CHARACTER — small round bottom-center character with antennae (special peeker!) */}
        <g
          className={`srms-char srms-char--blue ${getCharStateClass("blue")}`}
          style={{ transformOrigin: "282px 408px" }}
        >
          <g className="srms-char-motion">
            {/* Stubby legs */}
            <rect x="260" y="376" width="16" height="32" rx="3" fill="#3391FA" />
            <rect x="290" y="376" width="16" height="32" rx="3" fill="#3391FA" />
            {/* Antennae (framed neatly around Yellow's smile) */}
            <g className="srms-antennae srms-antennae--blue">
              <line
                x1="262"
                y1="294"
                x2="246"
                y2="260"
                stroke="#3391FA"
                strokeWidth="11"
                strokeLinecap="round"
              />
              <line
                x1="292"
                y1="292"
                x2="305"
                y2="256"
                stroke="#3391FA"
                strokeWidth="11"
                strokeLinecap="round"
              />
            </g>
            {/* Round body */}
            <ellipse cx="282" cy="336" rx="56" ry="54" fill="#3391FA" />
            {/* Face */}
            <g className="srms-char-face">
              {renderEye(EYE_SPECS[10])}
              {renderEye(EYE_SPECS[11])}
              {renderCheekBlush(247, 317, 346)}
              {renderOpenToothMouth(283, 355, 10, 11, "#143E7A", "blue")}
            </g>
          </g>
        </g>
      </svg>
    </div>
  );
}
