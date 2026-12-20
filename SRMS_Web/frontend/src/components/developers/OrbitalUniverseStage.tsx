import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import {
  ALL_ORBIT_MEMBERS,
  DEVELOPER_PROFILES,
  TA_MENTOR,
  type DeveloperProfile,
} from "../../data/developers";
import { DeveloperOrbMedia } from "./DeveloperOrbMedia";

export interface OrbScreenOffset {
  x: number;
  y: number;
}

interface OrbitalUniverseStageProps {
  selectedDeveloperId: string | null;
  reducedMotion: boolean;
  coarsePointer: boolean;
  onSelectDeveloper: (developerId: string, originOffset: OrbScreenOffset) => void;
}

interface OrbRuntimeState {
  angle: number;
  x: number;
  y: number;
  z: number;
  magX: number;
  magY: number;
  scale: number;
  opacity: number;
  haloOpacity: number;
  haloScale: number;
}

interface DustMote {
  id: number;
  left: string;
  top: string;
  size: number;
  delay: string;
  duration: string;
  opacity: number;
}

interface StageMetrics {
  width: number;
  height: number;
  baseRadius: number;
  centerOffsetX: number;
  centerOffsetY: number;
  isPortrait: boolean;
}

interface TaAnchorMetrics {
  cx: number;
  cy: number;
  orbitRx: number;
  orbitRy: number;
  glideRx: number;
  glideRy: number;
}

const PROXIMITY_RADIUS_PX = 180;
const MAX_MAGNETIC_PULL_PX = 14;

// Deterministic ambient particles (no Math.random drift across renders)
const AMBIENT_MOTES: readonly DustMote[] = [
  { id: 1, left: "9%", top: "16%", size: 2, delay: "0s", duration: "6.4s", opacity: 0.34 },
  { id: 2, left: "22%", top: "74%", size: 2.5, delay: "1.1s", duration: "7.2s", opacity: 0.26 },
  { id: 3, left: "34%", top: "22%", size: 1.5, delay: "2.2s", duration: "5.8s", opacity: 0.3 },
  { id: 4, left: "46%", top: "82%", size: 2, delay: "0.7s", duration: "6.8s", opacity: 0.24 },
  { id: 5, left: "58%", top: "14%", size: 2.5, delay: "1.8s", duration: "7.0s", opacity: 0.3 },
  { id: 6, left: "70%", top: "76%", size: 2, delay: "3.0s", duration: "6.4s", opacity: 0.28 },
  { id: 7, left: "82%", top: "20%", size: 2, delay: "0.9s", duration: "5.7s", opacity: 0.34 },
  { id: 8, left: "90%", top: "62%", size: 2.5, delay: "2.4s", duration: "7.6s", opacity: 0.25 },
  { id: 9, left: "15%", top: "48%", size: 1.5, delay: "1.5s", duration: "6.1s", opacity: 0.22 },
  { id: 10, left: "76%", top: "46%", size: 1.5, delay: "3.4s", duration: "6.9s", opacity: 0.24 },
  { id: 11, left: "30%", top: "60%", size: 2, delay: "2.0s", duration: "5.9s", opacity: 0.2 },
  { id: 12, left: "63%", top: "30%", size: 1.5, delay: "0.4s", duration: "6.6s", opacity: 0.26 },
  { id: 13, left: "86%", top: "84%", size: 2, delay: "1.9s", duration: "7.1s", opacity: 0.22 },
  { id: 14, left: "11%", top: "82%", size: 2, delay: "2.7s", duration: "6.5s", opacity: 0.24 },
];

const RING_SPECS = [
  { ring: 0, radiusX: 0.54, radiusY: 0.42, tiltDeg: -12.0 },
  { ring: 1, radiusX: 0.85, radiusY: 0.65, tiltDeg: 9.7 },
  { ring: 2, radiusX: 1.14, radiusY: 0.85, tiltDeg: -8.0 },
] as const;

function computeTaAnchor(metrics: StageMetrics): TaAnchorMetrics {
  const { width, height, baseRadius, centerOffsetX, centerOffsetY, isPortrait } = metrics;
  const outerRx = 1.14 * baseRadius * (isPortrait ? 0.84 : 1);
  const outerRy = 0.85 * baseRadius * (isPortrait ? 1.0 : 1);

  if (isPortrait) {
    const cx = -Math.min(width / 2 - 74, Math.max(58, outerRx * 0.56));
    const cy = Math.max(-height / 2 + 86, centerOffsetY - outerRy - 58);
    return { cx, cy, orbitRx: 40, orbitRy: 34, glideRx: 5, glideRy: 4 };
  }

  const leftEdgeOfOrbits = centerOffsetX - outerRx;
  const minCenterFromLeftWall = -width / 2 + 86;
  const desiredCx = leftEdgeOfOrbits - Math.min(126, Math.max(78, (width / 2 + leftEdgeOfOrbits) * 0.46));
  const cx = Math.max(minCenterFromLeftWall, desiredCx);

  return {
    cx,
    cy: centerOffsetY - 6,
    orbitRx: 54,
    orbitRy: 44,
    glideRx: 8,
    glideRy: 6,
  };
}

function computeTaPoint(anchor: TaAnchorMetrics, angle: number): { x: number; y: number } {
  return {
    x: anchor.cx + Math.cos(angle) * anchor.glideRx,
    y: anchor.cy + Math.sin(angle) * anchor.glideRy,
  };
}

function computeOrbitalPoint(
  dev: DeveloperProfile,
  angle: number,
  baseRadius: number,
  isPortrait: boolean
): { x: number; y: number; z: number } {
  const xAspect = isPortrait ? 0.84 : 1;
  const yAspect = isPortrait ? 1.0 : 1;
  const rawX = Math.cos(angle) * dev.orbit.radiusX * baseRadius * xAspect;
  const rawY = Math.sin(angle) * dev.orbit.radiusY * baseRadius * yAspect;
  const cosT = Math.cos(dev.orbit.tiltRad);
  const sinT = Math.sin(dev.orbit.tiltRad);
  return {
    x: rawX * cosT - rawY * sinT,
    y: rawX * sinT + rawY * cosT,
    z: Math.sin(angle),
  };
}

export function OrbitalUniverseStage({
  selectedDeveloperId,
  reducedMotion,
  coarsePointer,
  onSelectDeveloper,
}: OrbitalUniverseStageProps) {
  const stageRef = useRef<HTMLDivElement | null>(null);
  const orbNodeRefs = useRef<Record<string, HTMLDivElement | null>>({});
  const haloNodeRefs = useRef<Record<string, HTMLSpanElement | null>>({});
  const taNodeRef = useRef<HTMLDivElement | null>(null);
  const taHaloRef = useRef<HTMLSpanElement | null>(null);
  const taLineRefs = useRef<Record<string, SVGLineElement | null>>({});
  const taGradRefs = useRef<Record<string, SVGLinearGradientElement | null>>({});

  // Continuous animation state kept outside React state for zero per-frame re-renders
  const runtimeRef = useRef<Record<string, OrbRuntimeState>>({});
  const taRuntimeRef = useRef({
    angle: TA_MENTOR.orbit.initialAngleRad,
    x: -300,
    y: 0,
    magX: 0,
    magY: 0,
    scale: 1,
    opacity: 1,
    haloOpacity: 0.44,
    haloScale: 1,
  });
  const stageMetricsRef = useRef<StageMetrics>({
    width: 1020,
    height: 600,
    baseRadius: 196,
    centerOffsetX: 64,
    centerOffsetY: -18,
    isPortrait: false,
  });
  const pointerRef = useRef<{ active: boolean; x: number; y: number }>({
    active: false,
    x: 0,
    y: 0,
  });
  const hoveredIdRef = useRef<string | null>(null);
  const focusedIdRef = useRef<string | null>(null);
  const dockHighlightIdRef = useRef<string | null>(null);
  const taHoveredRef = useRef(false);
  const taFocusedRef = useRef(false);
  const taDockHighlightRef = useRef(false);
  const timeScaleRef = useRef(1);
  const activeTargetRef = useRef<{ id: string | null; direct: boolean }>({
    id: null,
    direct: false,
  });

  // Discrete React state — updates only on resize or target change
  const [stageSize, setStageSize] = useState<StageMetrics>(stageMetricsRef.current);
  const [activeTarget, setActiveTarget] = useState<{ id: string | null; direct: boolean }>({
    id: null,
    direct: false,
  });
  const [taActive, setTaActive] = useState(false);

  const isProfileOpen = selectedDeveloperId !== null;

  // Deterministic initial state for all 5 student developers
  useMemo(() => {
    for (const dev of DEVELOPER_PROFILES) {
      if (!runtimeRef.current[dev.id]) {
        const pt = computeOrbitalPoint(dev, dev.orbit.initialAngleRad, 196, false);
        runtimeRef.current[dev.id] = {
          angle: dev.orbit.initialAngleRad,
          x: pt.x + 64,
          y: pt.y - 18,
          z: pt.z,
          magX: 0,
          magY: 0,
          scale: 1,
          opacity: 1,
          haloOpacity: 0.42,
          haloScale: 1,
        };
      }
    }
  }, []);

  const syncTaConnectionLine = useCallback(
    (
      devId: string,
      taSvgX: number,
      taSvgY: number,
      devSvgX: number,
      devSvgY: number,
      opacity: number
    ) => {
      const line = taLineRefs.current[devId];
      if (line) {
        line.setAttribute("x1", taSvgX.toFixed(1));
        line.setAttribute("y1", taSvgY.toFixed(1));
        line.setAttribute("x2", devSvgX.toFixed(1));
        line.setAttribute("y2", devSvgY.toFixed(1));
        line.style.opacity = opacity.toFixed(3);
      }
      const grad = taGradRefs.current[devId];
      if (grad) {
        grad.setAttribute("x1", taSvgX.toFixed(1));
        grad.setAttribute("y1", taSvgY.toFixed(1));
        grad.setAttribute("x2", devSvgX.toFixed(1));
        grad.setAttribute("y2", devSvgY.toFixed(1));
      }
    },
    []
  );

  // Direct DOM positioning helper (used on resize, reduced-motion, and static settle)
  const applyStaticPositions = useCallback(
    (
      metrics: StageMetrics,
      highlightId: string | null,
      isTaHighlighted: boolean,
      isDimmedMode: boolean
    ) => {
      const { width, height, baseRadius, centerOffsetX, centerOffsetY, isPortrait } = metrics;
      const taAnchor = computeTaAnchor(metrics);
      const taPt = computeTaPoint(taAnchor, taRuntimeRef.current.angle);
      const taSt = taRuntimeRef.current;
      taSt.x = taPt.x;
      taSt.y = taPt.y;

      const taEl = taNodeRef.current;
      if (taEl) {
        const taScale = isDimmedMode ? 0.84 : isTaHighlighted ? 1.12 : 1;
        const taOpacity = isDimmedMode ? (selectedDeveloperId === TA_MENTOR.id ? 0 : 0.2) : 1;
        taEl.style.transform = `translate3d(${taSt.x.toFixed(2)}px, ${taSt.y.toFixed(2)}px, 0) scale(${taScale.toFixed(3)})`;
        taEl.style.opacity = taOpacity.toFixed(3);
        taEl.style.zIndex = isTaHighlighted ? "26" : "18";
      }
      if (taHaloRef.current) {
        taHaloRef.current.style.opacity = (isTaHighlighted ? 0.9 : 0.44).toFixed(3);
        taHaloRef.current.style.transform = `scale(${(isTaHighlighted ? 1.24 : 1).toFixed(3)})`;
      }

      const taSvgX = width / 2 + taSt.x;
      const taSvgY = height / 2 + taSt.y;

      for (const dev of DEVELOPER_PROFILES) {
        const state = runtimeRef.current[dev.id];
        if (!state) continue;
        const pt = computeOrbitalPoint(dev, state.angle, baseRadius, isPortrait);
        state.x = pt.x + centerOffsetX;
        state.y = pt.y + centerOffsetY;
        state.z = pt.z;

        const el = orbNodeRefs.current[dev.id];
        const halo = haloNodeRefs.current[dev.id];
        if (!el) continue;

        const depthScale = 0.9 + (pt.z + 1) * 0.08;
        const isHighlighted = highlightId === dev.id;
        const isOtherHighlighted = highlightId !== null && !isHighlighted;

        let targetScale = depthScale;
        let targetOpacity = 0.84 + (pt.z + 1) * 0.08;
        let tx = state.x;
        let ty = state.y;

        if (isDimmedMode) {
          tx = pt.x * 1.18 + centerOffsetX;
          ty = pt.y * 1.18 + centerOffsetY;
          targetScale = 0.78;
          targetOpacity = dev.id === selectedDeveloperId ? 0 : 0.18;
        } else if (isHighlighted) {
          targetScale = Math.max(depthScale, 1.04) * 1.14;
          targetOpacity = 1;
        } else if (isOtherHighlighted) {
          targetScale = depthScale * 0.94;
          targetOpacity = 0.42;
        }

        el.style.transform = `translate3d(${tx.toFixed(2)}px, ${ty.toFixed(2)}px, 0) scale(${targetScale.toFixed(3)})`;
        el.style.opacity = targetOpacity.toFixed(3);
        el.style.zIndex = isHighlighted ? "25" : String(Math.round(10 + (pt.z + 1) * 5));

        if (halo) {
          halo.style.opacity = (isHighlighted ? 0.92 : 0.4).toFixed(3);
          halo.style.transform = `scale(${(isHighlighted ? 1.26 : 1).toFixed(3)})`;
        }

        const lineOpacity = isDimmedMode
          ? 0.14
          : isTaHighlighted
            ? 0.95
            : isHighlighted
              ? 1
              : isOtherHighlighted
                ? 0.22
                : 0.64;
        syncTaConnectionLine(
          dev.id,
          taSvgX,
          taSvgY,
          width / 2 + tx,
          height / 2 + ty,
          lineOpacity
        );
      }
    },
    [selectedDeveloperId, syncTaConnectionLine]
  );

  // Responsive container measurement inside the bounded SRMS stage
  useEffect(() => {
    const stageEl = stageRef.current;
    if (!stageEl) return undefined;

    const updateMetrics = () => {
      const rect = stageEl.getBoundingClientRect();
      const width = Math.max(300, rect.width);
      const height = Math.max(460, rect.height);
      const isPortrait = width < 760;

      const topSafe = isPortrait ? 142 : 40;
      const bottomSafe = isPortrait ? 86 : 82;
      const usableHalfH = Math.max(108, (height - topSafe - bottomSafe) / 2);
      const centerOffsetY = Math.round((topSafe - bottomSafe) / 2);

      // Gently shift constellation right on desktop so Eng. Shahd's left orbit has clean space
      const centerOffsetX = isPortrait ? 0 : Math.round(Math.min(76, Math.max(48, width * 0.068)));

      const maxFromH = Math.max(108, (usableHalfH - 28) / 0.85);
      const maxFromW = isPortrait
        ? Math.max(104, (width - 78) / 2 / (1.14 * 0.84))
        : Math.max(132, (width - 190) / 2 / 1.14);

      const baseRadius = Math.min(maxFromW, maxFromH, isPortrait ? 164 : 238);

      const nextMetrics: StageMetrics = {
        width,
        height,
        baseRadius,
        centerOffsetX,
        centerOffsetY,
        isPortrait,
      };
      stageMetricsRef.current = nextMetrics;
      setStageSize(nextMetrics);

      applyStaticPositions(
        nextMetrics,
        hoveredIdRef.current ?? focusedIdRef.current ?? dockHighlightIdRef.current,
        taHoveredRef.current || taFocusedRef.current || taDockHighlightRef.current,
        isProfileOpen
      );
    };

    updateMetrics();

    if (typeof ResizeObserver !== "undefined") {
      const observer = new ResizeObserver(updateMetrics);
      observer.observe(stageEl);
      return () => observer.disconnect();
    }

    window.addEventListener("resize", updateMetrics);
    return () => window.removeEventListener("resize", updateMetrics);
  }, [reducedMotion, isProfileOpen, applyStaticPositions]);

  // Pointer proximity listeners (fine desktop pointers only)
  useEffect(() => {
    const stageEl = stageRef.current;
    if (!stageEl || coarsePointer || isProfileOpen) {
      pointerRef.current.active = false;
      return undefined;
    }

    const onPointerMove = (event: PointerEvent) => {
      if (event.pointerType === "touch") return;
      const rect = stageEl.getBoundingClientRect();
      pointerRef.current.active = true;
      pointerRef.current.x = event.clientX - (rect.left + rect.width / 2);
      pointerRef.current.y = event.clientY - (rect.top + rect.height / 2);
    };

    const onPointerLeave = () => {
      pointerRef.current.active = false;
      hoveredIdRef.current = null;
      taHoveredRef.current = false;
    };

    stageEl.addEventListener("pointermove", onPointerMove, { passive: true });
    stageEl.addEventListener("pointerleave", onPointerLeave);
    return () => {
      stageEl.removeEventListener("pointermove", onPointerMove);
      stageEl.removeEventListener("pointerleave", onPointerLeave);
    };
  }, [coarsePointer, isProfileOpen]);

  // Settle static positions when reduced motion or profile view is active
  useEffect(() => {
    if (!reducedMotion && !isProfileOpen) return undefined;
    applyStaticPositions(stageMetricsRef.current, activeTarget.id, taActive, isProfileOpen);
    return undefined;
  }, [reducedMotion, isProfileOpen, activeTarget.id, taActive, applyStaticPositions]);

  // Continuous 60fps orbital physics + magnetic proximity damping
  useEffect(() => {
    if (reducedMotion || isProfileOpen) return undefined;

    let rafId = 0;
    let lastTime = performance.now();
    let isPaused = typeof document !== "undefined" && document.hidden;

    const handleVisibilityChange = () => {
      isPaused = document.hidden;
      if (!isPaused) {
        lastTime = performance.now();
      }
    };

    document.addEventListener("visibilitychange", handleVisibilityChange);

    const tick = (now: number) => {
      rafId = window.requestAnimationFrame(tick);
      if (isPaused) return;

      const dt = Math.min(Math.max((now - lastTime) / 1000, 0.001), 0.05);
      lastTime = now;

      const metrics = stageMetricsRef.current;
      const { width, height, baseRadius, centerOffsetX, centerOffsetY, isPortrait } = metrics;
      const pointer = pointerRef.current;
      const directId = hoveredIdRef.current ?? focusedIdRef.current ?? dockHighlightIdRef.current;
      const taDirect = taHoveredRef.current || taFocusedRef.current || taDockHighlightRef.current;

      // 1. Proximity detection for subtle magnetic pull & speed damping
      let closestId: string | null = directId;
      let closestDist = directId ? 0 : Infinity;
      let taTargeted = taDirect;

      if (!directId && !taDirect && pointer.active && !coarsePointer) {
        const taDist = Math.hypot(
          pointer.x - taRuntimeRef.current.x,
          pointer.y - taRuntimeRef.current.y
        );
        if (taDist < PROXIMITY_RADIUS_PX * 0.82) {
          closestDist = taDist;
          taTargeted = true;
        }

        for (const dev of DEVELOPER_PROFILES) {
          const st = runtimeRef.current[dev.id];
          if (!st) continue;
          const dist = Math.hypot(pointer.x - st.x, pointer.y - st.y);
          if (dist < PROXIMITY_RADIUS_PX && dist < closestDist) {
            closestDist = dist;
            closestId = dev.id;
            taTargeted = false;
          }
        }
      }

      let proximityStrength = 0;
      if (directId || taDirect) {
        proximityStrength = 1;
      } else if ((closestId !== null || taTargeted) && closestDist < PROXIMITY_RADIUS_PX) {
        const linear = Math.max(0, Math.min(1, 1 - closestDist / PROXIMITY_RADIUS_PX));
        proximityStrength = linear * linear * (3 - 2 * linear);
      }

      const isDirectHover = Boolean(
        hoveredIdRef.current || focusedIdRef.current || dockHighlightIdRef.current
      );
      if (
        activeTargetRef.current.id !== closestId ||
        activeTargetRef.current.direct !== isDirectHover
      ) {
        activeTargetRef.current = { id: closestId, direct: isDirectHover };
        setActiveTarget({ id: closestId, direct: isDirectHover });
      }
      setTaActive((prev) => (prev === taTargeted ? prev : taTargeted));

      // 2. Smooth orbital speed damping (never abruptly freezes)
      const targetTimeScale =
        isDirectHover || taDirect
          ? taDirect
            ? 0.3
            : 0.04
          : closestId !== null
            ? 1 - proximityStrength * 0.82
            : taTargeted
              ? 1 - proximityStrength * 0.45
              : 1;
      const speedLerp = 1 - Math.exp(-dt * 6.5);
      timeScaleRef.current += (targetTimeScale - timeScaleRef.current) * speedLerp;

      const orbLerp = 1 - Math.exp(-dt * 10);

      // 2b. Advance Eng. Shahd's dedicated mentor orbit
      const taAnchor = computeTaAnchor(metrics);
      const taSt = taRuntimeRef.current;
      taSt.angle += TA_MENTOR.orbit.speedRad * timeScaleRef.current * dt;
      const taPt = computeTaPoint(taAnchor, taSt.angle);
      taSt.x = taPt.x;
      taSt.y = taPt.y;

      let taTargetMagX = 0;
      let taTargetMagY = 0;
      if (taTargeted && pointer.active && !coarsePointer && !taDockHighlightRef.current) {
        const taPullStrength = taDirect ? 0.12 : 0.1 * proximityStrength;
        const rawPullX = (pointer.x - taSt.x) * taPullStrength;
        const rawPullY = (pointer.y - taSt.y) * taPullStrength;
        const pullMag = Math.hypot(rawPullX, rawPullY);
        const maxTaPull = MAX_MAGNETIC_PULL_PX * 0.72;
        if (pullMag > maxTaPull) {
          const clampScale = maxTaPull / pullMag;
          taTargetMagX = rawPullX * clampScale;
          taTargetMagY = rawPullY * clampScale;
        } else {
          taTargetMagX = rawPullX;
          taTargetMagY = rawPullY;
        }
      }

      const taTargetScale = taTargeted ? (taDirect ? 1.13 : 1.07) : 1;
      const taTargetHaloOpacity = taTargeted ? 0.92 : 0.44;
      const taTargetHaloScale = taTargeted ? 1.24 : 1;
      taSt.magX += (taTargetMagX - taSt.magX) * orbLerp;
      taSt.magY += (taTargetMagY - taSt.magY) * orbLerp;
      taSt.scale += (taTargetScale - taSt.scale) * orbLerp;
      taSt.haloOpacity += (taTargetHaloOpacity - taSt.haloOpacity) * orbLerp;
      taSt.haloScale += (taTargetHaloScale - taSt.haloScale) * orbLerp;

      const taFinalX = taSt.x + taSt.magX;
      const taFinalY = taSt.y + taSt.magY;
      if (taNodeRef.current) {
        taNodeRef.current.style.transform = `translate3d(${taFinalX.toFixed(2)}px, ${taFinalY.toFixed(2)}px, 0) scale(${taSt.scale.toFixed(3)})`;
        taNodeRef.current.style.opacity = "1";
        taNodeRef.current.style.zIndex = taTargeted ? "26" : "18";
      }
      if (taHaloRef.current) {
        taHaloRef.current.style.opacity = taSt.haloOpacity.toFixed(3);
        taHaloRef.current.style.transform = `scale(${taSt.haloScale.toFixed(3)})`;
      }

      const taSvgX = width / 2 + taFinalX;
      const taSvgY = height / 2 + taFinalY;

      // 3. Advance the 5 student developer orbs across 3 elliptical rings
      for (const dev of DEVELOPER_PROFILES) {
        const st = runtimeRef.current[dev.id];
        if (!st) continue;

        st.angle += dev.orbit.speedRad * timeScaleRef.current * dt;
        const pt = computeOrbitalPoint(dev, st.angle, baseRadius, isPortrait);
        st.x = pt.x + centerOffsetX;
        st.y = pt.y + centerOffsetY;
        st.z = pt.z;

        const isTargeted = closestId === dev.id;
        const isOtherTargeted = closestId !== null && !isTargeted;

        let targetMagX = 0;
        let targetMagY = 0;
        if (isTargeted && pointer.active && !coarsePointer && !dockHighlightIdRef.current) {
          const pullStrength = isDirectHover ? 0.13 : 0.11 * proximityStrength;
          const rawPullX = (pointer.x - st.x) * pullStrength;
          const rawPullY = (pointer.y - st.y) * pullStrength;
          const pullMag = Math.hypot(rawPullX, rawPullY);
          if (pullMag > MAX_MAGNETIC_PULL_PX) {
            const clampScale = MAX_MAGNETIC_PULL_PX / pullMag;
            targetMagX = rawPullX * clampScale;
            targetMagY = rawPullY * clampScale;
          } else {
            targetMagX = rawPullX;
            targetMagY = rawPullY;
          }
        }

        const depthScale = 0.9 + (pt.z + 1) * 0.085;
        const depthOpacity = 0.86 + (pt.z + 1) * 0.07;

        let targetScale = depthScale;
        let targetOpacity = depthOpacity;
        let targetHaloOpacity = 0.24 + (pt.z + 1) * 0.06;
        let targetHaloScale = 0.96 + (pt.z + 1) * 0.04;

        if (isTargeted) {
          const boost = isDirectHover ? 0.16 : 0.11 * proximityStrength;
          targetScale = Math.max(depthScale, 1.02) + boost;
          targetOpacity = 1;
          targetHaloOpacity = isDirectHover ? 0.84 : 0.42 + proximityStrength * 0.36;
          targetHaloScale = isDirectHover ? 1.24 : 1.06 + proximityStrength * 0.16;
        } else if (isOtherTargeted) {
          const dimAmount = isDirectHover ? 1 : proximityStrength;
          targetScale = depthScale * (1 - 0.05 * dimAmount);
          targetOpacity = depthOpacity * (1 - 0.36 * dimAmount);
          targetHaloOpacity = 0.12 * (1 - 0.5 * dimAmount);
          targetHaloScale = 0.92;
        }

        st.magX += (targetMagX - st.magX) * orbLerp;
        st.magY += (targetMagY - st.magY) * orbLerp;
        st.scale += (targetScale - st.scale) * orbLerp;
        st.opacity += (targetOpacity - st.opacity) * orbLerp;
        st.haloOpacity += (targetHaloOpacity - st.haloOpacity) * orbLerp;
        st.haloScale += (targetHaloScale - st.haloScale) * orbLerp;

        const finalX = st.x + st.magX;
        const finalY = st.y + st.magY;
        const el = orbNodeRefs.current[dev.id];
        if (el) {
          el.style.transform = `translate3d(${finalX.toFixed(2)}px, ${finalY.toFixed(2)}px, 0) scale(${st.scale.toFixed(3)})`;
          el.style.opacity = st.opacity.toFixed(3);
          el.style.zIndex = isTargeted ? "25" : String(Math.round(10 + (pt.z + 1) * 5));
        }

        const haloEl = haloNodeRefs.current[dev.id];
        if (haloEl) {
          haloEl.style.opacity = st.haloOpacity.toFixed(3);
          haloEl.style.transform = `scale(${st.haloScale.toFixed(3)})`;
        }

        const lineOpacity = taTargeted
          ? 0.96
          : isTargeted
            ? 0.96
            : isOtherTargeted
              ? 0.2
              : 0.62;
        syncTaConnectionLine(
          dev.id,
          taSvgX,
          taSvgY,
          width / 2 + finalX,
          height / 2 + finalY,
          lineOpacity
        );
      }
    };

    rafId = window.requestAnimationFrame(tick);

    return () => {
      window.cancelAnimationFrame(rafId);
      document.removeEventListener("visibilitychange", handleVisibilityChange);
    };
  }, [reducedMotion, coarsePointer, isProfileOpen, syncTaConnectionLine]);

  const handleSelect = useCallback(
    (devId: string) => {
      const st = runtimeRef.current[devId];
      const offset: OrbScreenOffset = st
        ? { x: st.x + st.magX, y: st.y + st.magY }
        : { x: 0, y: 0 };
      hoveredIdRef.current = null;
      focusedIdRef.current = null;
      dockHighlightIdRef.current = null;
      taHoveredRef.current = false;
      taFocusedRef.current = false;
      taDockHighlightRef.current = false;
      setTaActive(false);
      setActiveTarget({ id: null, direct: false });
      onSelectDeveloper(devId, offset);
    },
    [onSelectDeveloper]
  );

  const handleSelectTa = useCallback(() => {
    const st = taRuntimeRef.current;
    const offset: OrbScreenOffset = { x: st.x + st.magX, y: st.y + st.magY };
    taHoveredRef.current = false;
    taFocusedRef.current = false;
    taDockHighlightRef.current = false;
    hoveredIdRef.current = null;
    focusedIdRef.current = null;
    dockHighlightIdRef.current = null;
    setTaActive(false);
    setActiveTarget({ id: null, direct: false });
    onSelectDeveloper(TA_MENTOR.id, offset);
  }, [onSelectDeveloper]);

  const svgWidth = stageSize.width;
  const svgHeight = stageSize.height;
  const centerX = svgWidth / 2 + stageSize.centerOffsetX;
  const centerY = svgHeight / 2 + stageSize.centerOffsetY;
  const xAspect = stageSize.isPortrait ? 0.84 : 1;
  const yAspect = stageSize.isPortrait ? 1.0 : 1;
  const taAnchor = computeTaAnchor(stageSize);
  const taCenterSvgX = svgWidth / 2 + taAnchor.cx;
  const taCenterSvgY = svgHeight / 2 + taAnchor.cy;
  const activeDeveloper = activeTarget.id
    ? DEVELOPER_PROFILES.find((dev) => dev.id === activeTarget.id)
    : undefined;
  const activeRing = activeDeveloper?.orbit.ring ?? null;

  return (
    <section
      ref={stageRef}
      className={`srms-dev-stage${reducedMotion ? " srms-dev-stage--reduced" : ""}`}
      aria-label="Interactive SRMS orbital team visualization"
    >
      {/* Subtle Ambient Particles */}
      <div className="srms-dev-stage__motes" aria-hidden="true">
        {AMBIENT_MOTES.map((mote) => (
          <span
            key={mote.id}
            className="srms-dev-stage__mote"
            style={{
              left: mote.left,
              top: mote.top,
              width: `${mote.size}px`,
              height: `${mote.size}px`,
              animationDelay: mote.delay,
              animationDuration: mote.duration,
              opacity: mote.opacity,
            }}
          />
        ))}
      </div>

      {/* Top Subtle Stage Hint */}
      <div className="srms-dev-stage__hud" aria-hidden="true">
        <span className="srms-dev-stage__hud-badge">
          <span className="srms-dev-stage__hud-dot" />
          <span>3 Elliptical Orbits · 1 Mentor Axis</span>
        </span>
        <span className="srms-dev-stage__hud-hint">
          {coarsePointer
            ? "Tap an orb or select below to inspect profile"
            : "Move near an orb to slow orbit · Click to explore profile"}
        </span>
      </div>

      {/* Concentric Elliptical Tracks + Mentor Connection Lines */}
      <svg
        className="srms-dev-stage__tracks"
        viewBox={`0 0 ${svgWidth} ${svgHeight}`}
        preserveAspectRatio="xMidYMid meet"
        aria-hidden="true"
      >
        <defs>
          <radialGradient id="srms-dev-core-ambient" cx="50%" cy="50%" r="50%">
            <stop offset="0%" stopColor="rgba(124, 117, 230, 0.1)" />
            <stop offset="56%" stopColor="rgba(124, 117, 230, 0.03)" />
            <stop offset="100%" stopColor="rgba(124, 117, 230, 0)" />
          </radialGradient>
          <radialGradient id="srms-dev-ta-ambient" cx="50%" cy="50%" r="50%">
            <stop offset="0%" stopColor="rgba(181, 137, 61, 0.11)" />
            <stop offset="56%" stopColor="rgba(124, 117, 230, 0.03)" />
            <stop offset="100%" stopColor="rgba(181, 137, 61, 0)" />
          </radialGradient>
          {DEVELOPER_PROFILES.map((dev) => (
            <linearGradient
              key={dev.id}
              id={`srms-dev-ta-link-${dev.id}`}
              ref={(el) => {
                taGradRefs.current[dev.id] = el;
              }}
              gradientUnits="userSpaceOnUse"
              x1={taCenterSvgX}
              y1={taCenterSvgY}
              x2={centerX}
              y2={centerY}
            >
              <stop offset="0%" className="srms-dev-ta-stop srms-dev-ta-stop--start" />
              <stop offset="38%" className="srms-dev-ta-stop srms-dev-ta-stop--mid" />
              <stop offset="76%" className="srms-dev-ta-stop srms-dev-ta-stop--fade" />
              <stop offset="100%" className="srms-dev-ta-stop srms-dev-ta-stop--end" />
            </linearGradient>
          ))}
        </defs>

        <circle
          cx={centerX}
          cy={centerY}
          r={Math.max(120, stageSize.baseRadius * 1.08)}
          fill="url(#srms-dev-core-ambient)"
        />

        <circle
          cx={taCenterSvgX}
          cy={taCenterSvgY}
          r={Math.max(76, taAnchor.orbitRx * 1.55)}
          fill="url(#srms-dev-ta-ambient)"
        />

        {RING_SPECS.map((spec) => {
          const rx = spec.radiusX * stageSize.baseRadius * xAspect;
          const ry = spec.radiusY * stageSize.baseRadius * yAspect;
          const isRingActive = activeRing === spec.ring;
          return (
            <ellipse
              key={spec.ring}
              className={`srms-dev-track srms-dev-track--r${spec.ring}${isRingActive ? " srms-dev-track--active" : ""}`}
              style={
                isRingActive && activeDeveloper
                  ? { stroke: `rgba(${activeDeveloper.orbit.glowRgb}, 0.78)` }
                  : undefined
              }
              cx={centerX}
              cy={centerY}
              rx={rx}
              ry={ry}
              transform={`rotate(${spec.tiltDeg} ${centerX} ${centerY})`}
            />
          );
        })}

        {/* Dedicated Mentor Orbit Tracks for Eng. Shahd */}
        <ellipse
          className={`srms-dev-track srms-dev-track--ta${taActive ? " srms-dev-track--ta-active" : ""}`}
          cx={taCenterSvgX}
          cy={taCenterSvgY}
          rx={taAnchor.orbitRx}
          ry={taAnchor.orbitRy}
          transform={`rotate(-12 ${taCenterSvgX} ${taCenterSvgY})`}
        />
        <ellipse
          className={`srms-dev-track srms-dev-track--ta-outer${taActive ? " srms-dev-track--ta-active" : ""}`}
          cx={taCenterSvgX}
          cy={taCenterSvgY}
          rx={taAnchor.orbitRx + 14}
          ry={taAnchor.orbitRy + 11}
          transform={`rotate(8 ${taCenterSvgX} ${taCenterSvgY})`}
        />

        {/* Dynamic Connection Lines between Eng. Shahd & the 5 Student Developers */}
        {DEVELOPER_PROFILES.map((dev) => (
          <line
            key={`ta-link-${dev.id}`}
            ref={(el) => {
              taLineRefs.current[dev.id] = el;
            }}
            className="srms-dev-ta-line"
            x1={taCenterSvgX}
            y1={taCenterSvgY}
            x2={centerX}
            y2={centerY}
            stroke={`url(#srms-dev-ta-link-${dev.id})`}
          />
        ))}
      </svg>

      {/* Central SRMS Gravity Core */}
      <div
        className="srms-dev-core"
        style={{
          transform: `translate(calc(-50% + ${stageSize.centerOffsetX}px), calc(-50% + ${stageSize.centerOffsetY}px))`,
        }}
        aria-hidden="true"
      >
        <span className="srms-dev-core__glow" />
        <span className="srms-dev-core__ring srms-dev-core__ring--outer" />
        <span className="srms-dev-core__ring srms-dev-core__ring--inner" />
        <span className="srms-dev-core__nucleus">
          <span className="srms-dev-core__mark">SRMS</span>
        </span>
      </div>

      {/* Orbiting Developer Spheres + TA Mentor Orb */}
      <div className="srms-dev-stage__orbs">
        {DEVELOPER_PROFILES.map((dev) => {
          const isTargeted = activeTarget.id === dev.id;
          const isDirect = isTargeted && activeTarget.direct;
          return (
            <div
              key={dev.id}
              ref={(el) => {
                orbNodeRefs.current[dev.id] = el;
              }}
              className={`srms-dev-orb-anchor${dev.isLead ? " srms-dev-orb-anchor--lead" : ""}${isTargeted ? " srms-dev-orb-anchor--targeted" : ""}${isDirect ? " srms-dev-orb-anchor--hovered" : ""}`}
            >
              <button
                type="button"
                className="srms-dev-orb"
                style={
                  {
                    "--srms-dev-glow-rgb": dev.orbit.glowRgb,
                    "--srms-dev-rim": dev.orbit.rimTint,
                  } as React.CSSProperties
                }
                aria-label={`${dev.fullName} — ${dev.role}. Explore developer profile.`}
                onClick={() => handleSelect(dev.id)}
                onPointerEnter={(e) => {
                  if (e.pointerType === "touch") return;
                  hoveredIdRef.current = dev.id;
                  if (reducedMotion) {
                    setActiveTarget({ id: dev.id, direct: true });
                  }
                }}
                onPointerLeave={(e) => {
                  if (e.pointerType === "touch") return;
                  if (hoveredIdRef.current === dev.id) {
                    hoveredIdRef.current = null;
                  }
                  if (reducedMotion) {
                    setActiveTarget({
                      id: focusedIdRef.current,
                      direct: Boolean(focusedIdRef.current),
                    });
                  }
                }}
                onFocus={() => {
                  focusedIdRef.current = dev.id;
                  setActiveTarget({ id: dev.id, direct: true });
                }}
                onBlur={() => {
                  if (focusedIdRef.current === dev.id) {
                    focusedIdRef.current = null;
                  }
                  if (reducedMotion) {
                    setActiveTarget({
                      id: hoveredIdRef.current,
                      direct: Boolean(hoveredIdRef.current),
                    });
                  }
                }}
              >
                <span
                  ref={(el) => {
                    haloNodeRefs.current[dev.id] = el;
                  }}
                  className="srms-dev-orb__halo"
                  aria-hidden="true"
                />
                <span className="srms-dev-orb__orbit-ring" aria-hidden="true">
                  <span className="srms-dev-orb__spark" />
                </span>
                <span
                  className={`srms-dev-orb__sphere${dev.photoUrl ? " srms-dev-orb__sphere--photo" : ""}`}
                  aria-hidden="true"
                >
                  <DeveloperOrbMedia
                    photoUrl={dev.photoUrl}
                    initial={dev.initial}
                    alt={dev.fullName}
                    imgClassName="srms-dev-orb__photo"
                    initialClassName="srms-dev-orb__initial"
                  />
                  <span className="srms-dev-orb__specular" />
                  <span className="srms-dev-orb__inner-glow" />
                </span>
              </button>

              {/* Floating Name & Role Callout */}
              <div
                className={`srms-dev-orb__callout${isTargeted ? " srms-dev-orb__callout--visible" : ""}${isDirect ? " srms-dev-orb__callout--direct" : ""}`}
                aria-hidden="true"
              >
                <div className="srms-dev-orb__callout-head">
                  <span className="srms-dev-orb__name">{dev.shortName}</span>
                  {dev.isLead ? <span className="srms-dev-orb__lead-tag">Lead</span> : null}
                </div>
                <span className="srms-dev-orb__focus">{dev.focusLabel}</span>
                <span className="srms-dev-orb__hint">Open Profile</span>
              </div>
            </div>
          );
        })}

        {/* Dedicated TA Mentor Orbit — Eng. Shahd */}
        <div
          ref={taNodeRef}
          className={`srms-dev-orb-anchor srms-dev-ta-anchor${taActive ? " srms-dev-orb-anchor--targeted" : ""}`}
        >
          <button
            type="button"
            className="srms-dev-orb srms-dev-ta-orb"
            style={
              {
                "--srms-dev-glow-rgb": TA_MENTOR.orbit.glowRgb,
                "--srms-dev-rim": TA_MENTOR.orbit.rimTint,
              } as React.CSSProperties
            }
            aria-label={`${TA_MENTOR.fullName} — ${TA_MENTOR.role}. Open mentor profile.`}
            onClick={handleSelectTa}
            onPointerEnter={(e) => {
              if (e.pointerType === "touch") return;
              taHoveredRef.current = true;
              if (reducedMotion) setTaActive(true);
            }}
            onPointerLeave={(e) => {
              if (e.pointerType === "touch") return;
              taHoveredRef.current = false;
              if (reducedMotion) {
                setTaActive(taFocusedRef.current || taDockHighlightRef.current);
              }
            }}
            onFocus={() => {
              taFocusedRef.current = true;
              setTaActive(true);
            }}
            onBlur={() => {
              taFocusedRef.current = false;
              if (reducedMotion) {
                setTaActive(taHoveredRef.current || taDockHighlightRef.current);
              }
            }}
          >
            <span
              ref={taHaloRef}
              className="srms-dev-orb__halo srms-dev-ta-orb__halo"
              aria-hidden="true"
            />
            <span className="srms-dev-orb__orbit-ring srms-dev-ta-orb__ring" aria-hidden="true">
              <span className="srms-dev-orb__spark srms-dev-ta-orb__spark" />
            </span>
            <span className="srms-dev-orb__sphere srms-dev-ta-orb__sphere" aria-hidden="true">
              <DeveloperOrbMedia
                photoUrl={TA_MENTOR.photoUrl}
                initial={TA_MENTOR.initial}
                alt={TA_MENTOR.fullName}
                imgClassName="srms-dev-orb__photo"
                initialClassName="srms-dev-orb__initial srms-dev-ta-orb__initial"
              />
              <span className="srms-dev-orb__specular" />
              <span className="srms-dev-orb__inner-glow" />
            </span>
          </button>

          <div
            className={`srms-dev-ta-badge${taActive ? " srms-dev-ta-badge--active" : ""}`}
            aria-hidden="true"
          >
            <span className="srms-dev-ta-badge__name">{TA_MENTOR.shortName}</span>
            <span className="srms-dev-ta-badge__role">
              {taActive ? "Open Mentor Profile" : "TA · Project Mentor"}
            </span>
          </div>
        </div>
      </div>

      {/* Bottom Quick-Select Dock (All 6 Members — Touch & Keyboard Accessible) */}
      <nav className="srms-dev-dock" aria-label="Quick select team member">
        {ALL_ORBIT_MEMBERS.map((member) => {
          const isMemberActive = member.isTa ? taActive : activeTarget.id === member.id;
          return (
            <button
              key={member.id}
              type="button"
              style={
                {
                  "--srms-dev-glow-rgb": member.orbit.glowRgb,
                  "--srms-dev-rim": member.orbit.rimTint,
                } as React.CSSProperties
              }
              className={`srms-dev-dock__pill${member.isTa ? " srms-dev-dock__pill--ta" : ""}${member.isLead ? " srms-dev-dock__pill--lead" : ""}${isMemberActive ? " srms-dev-dock__pill--active" : ""}`}
              onClick={() => (member.isTa ? handleSelectTa() : handleSelect(member.id))}
              onPointerEnter={(e) => {
                if (e.pointerType === "touch") return;
                if (member.isTa) {
                  taDockHighlightRef.current = true;
                  if (reducedMotion) setTaActive(true);
                } else {
                  dockHighlightIdRef.current = member.id;
                  if (reducedMotion) setActiveTarget({ id: member.id, direct: true });
                }
              }}
              onPointerLeave={(e) => {
                if (e.pointerType === "touch") return;
                if (member.isTa) {
                  taDockHighlightRef.current = false;
                  if (reducedMotion) setTaActive(false);
                } else if (dockHighlightIdRef.current === member.id) {
                  dockHighlightIdRef.current = null;
                  if (reducedMotion) setActiveTarget({ id: null, direct: false });
                }
              }}
              onFocus={() => {
                if (member.isTa) {
                  taDockHighlightRef.current = true;
                  setTaActive(true);
                } else {
                  dockHighlightIdRef.current = member.id;
                  setActiveTarget({ id: member.id, direct: true });
                }
              }}
              onBlur={() => {
                if (member.isTa) {
                  taDockHighlightRef.current = false;
                  if (reducedMotion) setTaActive(false);
                } else if (dockHighlightIdRef.current === member.id) {
                  dockHighlightIdRef.current = null;
                  if (reducedMotion) setActiveTarget({ id: null, direct: false });
                }
              }}
            >
              <span className="srms-dev-dock__avatar" aria-hidden="true">
                <DeveloperOrbMedia
                  photoUrl={member.photoUrl}
                  initial={member.initial}
                  alt=""
                  imgClassName="srms-dev-dock__photo"
                  initialClassName="srms-dev-dock__initial"
                />
              </span>
              <span className="srms-dev-dock__name">{member.shortName}</span>
              {member.isLead ? <span className="srms-dev-dock__tag">Lead</span> : null}
              {member.isTa ? <span className="srms-dev-dock__tag srms-dev-dock__tag--ta">TA</span> : null}
            </button>
          );
        })}
      </nav>
    </section>
  );
}
