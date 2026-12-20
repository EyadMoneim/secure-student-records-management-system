import { useEffect, useMemo, useState } from "react";
import type { DeveloperProfile, OrbitContributionNode } from "../../data/developers";
import { ArrowRightIcon } from "../common/Icons";
import { DeveloperOrbMedia } from "./DeveloperOrbMedia";
import type { OrbScreenOffset } from "./OrbitalUniverseStage";

interface ContributionOrbitGraphProps {
  developer: DeveloperProfile;
  originOffset: OrbScreenOffset;
  reducedMotion: boolean;
  onSwitchDeveloper?: (developerId: string) => void;
}

interface ProjectedNode {
  node: OrbitContributionNode;
  x: number;
  y: number;
  pathD: string;
}

const VIEW_W = 560;
const VIEW_H = 380;
const CX = VIEW_W / 2;
const CY = VIEW_H / 2;
const ORBIT_RX = 168;
const ORBIT_RY = 124;

function projectNodes(nodes: readonly OrbitContributionNode[]): ProjectedNode[] {
  return nodes.map((node) => {
    const rad = (node.angleDeg * Math.PI) / 180;
    const x = CX + Math.cos(rad) * ORBIT_RX * node.radiusScale;
    const y = CY + Math.sin(rad) * ORBIT_RY * node.radiusScale;

    const midX = (CX + x) / 2;
    const midY = (CY + y) / 2;
    const dx = x - CX;
    const dy = y - CY;
    const len = Math.hypot(dx, dy) || 1;
    const curveOffset = y < CY ? -18 : 18;
    const ctrlX = midX + (-dy / len) * curveOffset;
    const ctrlY = midY + (dx / len) * curveOffset;

    return {
      node,
      x,
      y,
      pathD: `M ${CX} ${CY} Q ${ctrlX.toFixed(1)} ${ctrlY.toFixed(1)} ${x.toFixed(1)} ${y.toFixed(1)}`,
    };
  });
}

export function ContributionOrbitGraph({
  developer,
  originOffset,
  reducedMotion,
  onSwitchDeveloper,
}: ContributionOrbitGraphProps) {
  const [activeNodeId, setActiveNodeId] = useState<string | null>(
    developer.orbitNodes[0]?.id ?? null
  );
  const [hoveredNodeId, setHoveredNodeId] = useState<string | null>(null);

  useEffect(() => {
    setActiveNodeId(developer.orbitNodes[0]?.id ?? null);
    setHoveredNodeId(null);
  }, [developer.id, developer.orbitNodes]);

  const projected = useMemo(() => projectNodes(developer.orbitNodes), [developer.orbitNodes]);
  const inspectedId = hoveredNodeId ?? activeNodeId ?? developer.orbitNodes[0]?.id ?? null;
  const inspectedNode =
    developer.orbitNodes.find((n) => n.id === inspectedId) ?? developer.orbitNodes[0] ?? null;

  const clampedStartX = Math.max(-180, Math.min(180, originOffset.x * 0.45));
  const clampedStartY = Math.max(-130, Math.min(130, originOffset.y * 0.45));
  const accentRgb = developer.orbit.glowRgb;

  return (
    <div
      className={`srms-dev-graph${developer.isTa ? " srms-dev-graph--ta" : ""}${reducedMotion ? " srms-dev-graph--reduced" : ""}`}
      style={
        {
          "--srms-dev-glow-rgb": developer.orbit.glowRgb,
          "--srms-dev-rim": developer.orbit.rimTint,
        } as React.CSSProperties
      }
    >
      <div className="srms-dev-graph__canvas">
        {/* SVG Guide Rings, Curved Beams & Travelling Pulses */}
        <svg
          className="srms-dev-graph__svg"
          viewBox={`0 0 ${VIEW_W} ${VIEW_H}`}
          preserveAspectRatio="xMidYMid meet"
          aria-hidden="true"
        >
          <defs>
            <linearGradient
              id={`srms-dev-beam-${developer.id}`}
              x1="0%"
              y1="0%"
              x2="100%"
              y2="100%"
            >
              <stop offset="0%" stopColor={`rgba(${accentRgb}, 0.22)`} />
              <stop offset="50%" stopColor={`rgba(${accentRgb}, 0.92)`} />
              <stop offset="100%" stopColor={`rgba(${accentRgb}, 0.3)`} />
            </linearGradient>
          </defs>

          <ellipse
            className="srms-dev-graph__guide-ring"
            cx={CX}
            cy={CY}
            rx={ORBIT_RX}
            ry={ORBIT_RY}
          />
          <ellipse
            className="srms-dev-graph__guide-ring srms-dev-graph__guide-ring--inner"
            cx={CX}
            cy={CY}
            rx={ORBIT_RX * 0.54}
            ry={ORBIT_RY * 0.54}
          />

          {projected.map(({ node, pathD }, idx) => {
            const isHighlighted = inspectedId === node.id;
            return (
              <g key={node.id}>
                <path
                  d={pathD}
                  className={`srms-dev-graph__beam-base${isHighlighted ? " srms-dev-graph__beam-base--active" : ""}`}
                />
                {!reducedMotion ? (
                  <path
                    d={pathD}
                    pathLength={100}
                    stroke={`url(#srms-dev-beam-${developer.id})`}
                    className={`srms-dev-graph__beam-pulse${isHighlighted ? " srms-dev-graph__beam-pulse--active" : ""}`}
                    style={{ animationDelay: `${idx * 0.45}s` }}
                  />
                ) : null}
              </g>
            );
          })}
        </svg>

        {/* Central Expanded Profile Orb (Smoothly Enters from Orbital Direction) */}
        <div
          key={`center-orb-${developer.id}`}
          className="srms-dev-graph__center-orb"
          style={
            {
              "--srms-dev-glow-rgb": developer.orbit.glowRgb,
              "--srms-dev-rim": developer.orbit.rimTint,
              "--srms-dev-start-x": `${clampedStartX.toFixed(1)}px`,
              "--srms-dev-start-y": `${clampedStartY.toFixed(1)}px`,
            } as React.CSSProperties
          }
        >
          <span className="srms-dev-profile-orb__aura" aria-hidden="true" />
          <span className="srms-dev-profile-orb__ring" aria-hidden="true">
            <span className="srms-dev-profile-orb__ring-dot" />
          </span>
          <span
            className={`srms-dev-profile-orb__sphere${developer.photoUrl ? " srms-dev-profile-orb__sphere--photo" : ""}${developer.isTa ? " srms-dev-profile-orb__sphere--ta" : ""}`}
            aria-hidden="true"
          >
            <DeveloperOrbMedia
              photoUrl={developer.photoUrl}
              initial={developer.initial}
              alt={developer.fullName}
              imgClassName="srms-dev-profile-orb__photo"
              initialClassName="srms-dev-profile-orb__initial"
            />
            <span className="srms-dev-profile-orb__specular" />
            <span className="srms-dev-profile-orb__core-glow" />
          </span>
        </div>

        {/* Interactive Satellite Contribution Nodes */}
        {projected.map(({ node, x, y }, idx) => {
          const isHighlighted = inspectedId === node.id;
          const leftPct = (x / VIEW_W) * 100;
          const topPct = (y / VIEW_H) * 100;

          return (
            <button
              key={node.id}
              type="button"
              className={`srms-dev-node${isHighlighted ? " srms-dev-node--active" : ""}`}
              style={
                {
                  left: `${leftPct.toFixed(2)}%`,
                  top: `${topPct.toFixed(2)}%`,
                  "--srms-dev-node-delay": `${110 + idx * 45}ms`,
                } as React.CSSProperties
              }
              aria-pressed={isHighlighted}
              onPointerEnter={(e) => {
                if (e.pointerType === "touch") return;
                setHoveredNodeId(node.id);
              }}
              onPointerLeave={(e) => {
                if (e.pointerType === "touch") return;
                setHoveredNodeId((prev) => (prev === node.id ? null : prev));
              }}
              onFocus={() => setActiveNodeId(node.id)}
              onClick={() => setActiveNodeId(node.id)}
            >
              <span className="srms-dev-node__dot" aria-hidden="true">
                <span className="srms-dev-node__pulse" />
              </span>
              <span className="srms-dev-node__label">{node.label}</span>
            </button>
          );
        })}
      </div>

      {/* Live Inspected Node Readout */}
      {inspectedNode ? (
        <div className="srms-dev-graph__detail" role="region" aria-live="polite">
          <div className="srms-dev-graph__detail-top">
            <span className="srms-dev-graph__detail-category">{inspectedNode.category}</span>
            {inspectedNode.tag ? (
              <span className="srms-dev-graph__detail-tag">{inspectedNode.tag}</span>
            ) : null}
          </div>
          <h3 className="srms-dev-graph__detail-title">{inspectedNode.label}</h3>
          <p className="srms-dev-graph__detail-desc">{inspectedNode.description}</p>
          {inspectedNode.linkedDeveloperId && onSwitchDeveloper ? (
            <button
              type="button"
              className="srms-dev-graph__jump-btn"
              onClick={() => onSwitchDeveloper(inspectedNode.linkedDeveloperId!)}
            >
              <span>Inspect teammate profile</span>
              <ArrowRightIcon width={14} height={14} />
            </button>
          ) : null}
        </div>
      ) : null}
    </div>
  );
}
