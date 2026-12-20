import { useCallback, useEffect, useState } from "react";
import { DeveloperProfileStage } from "../../components/developers/DeveloperProfileStage";
import {
  OrbitalUniverseStage,
  type OrbScreenOffset,
} from "../../components/developers/OrbitalUniverseStage";
import { OrbitIcon } from "../../components/common/Icons";
import { DEVELOPER_PROFILES, getDeveloperById } from "../../data/developers";
import { useCoarsePointer } from "../../hooks/useCoarsePointer";
import { useReducedMotion } from "../../hooks/useReducedMotion";
import "../../styles/developers.css";

export function DevelopersPage() {
  const reducedMotion = useReducedMotion();
  const coarsePointer = useCoarsePointer();

  const [selectedDeveloperId, setSelectedDeveloperId] = useState<string | null>(null);
  const [selectedOrigin, setSelectedOrigin] = useState<OrbScreenOffset>({ x: 0, y: 0 });

  const selectedDeveloper = getDeveloperById(selectedDeveloperId);

  const handleSelectDeveloper = useCallback(
    (developerId: string, originOffset: OrbScreenOffset) => {
      setSelectedOrigin(originOffset);
      setSelectedDeveloperId(developerId);
      if (typeof window !== "undefined") {
        window.scrollTo({ top: 0, behavior: reducedMotion ? "auto" : "smooth" });
      }
    },
    [reducedMotion]
  );

  const handleBackToUniverse = useCallback(() => {
    setSelectedDeveloperId(null);
  }, []);

  const handleSwitchDeveloper = useCallback(
    (developerId: string) => {
      setSelectedOrigin({ x: 0, y: -28 });
      setSelectedDeveloperId(developerId);
      if (typeof window !== "undefined") {
        window.scrollTo({ top: 0, behavior: reducedMotion ? "auto" : "smooth" });
      }
    },
    [reducedMotion]
  );

  // Escape closes an open developer profile and returns to the Orbital Universe
  useEffect(() => {
    if (!selectedDeveloperId) return undefined;
    const onKeyDown = (event: KeyboardEvent) => {
      if (event.key !== "Escape") return;
      event.preventDefault();
      setSelectedDeveloperId(null);
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, [selectedDeveloperId]);

  return (
    <div className="shell-content srms-dev-page">
      {!selectedDeveloper ? (
        <>
          {/* SRMS Light Editorial Header framing the Orbital Showcase */}
          <header className="srms-dev-header">
            <div className="srms-dev-header__copy">
              <span className="srms-dev-header__kicker">
                <OrbitIcon width={13} height={13} />
                <span>SRMS Project Team · Orbital Universe</span>
              </span>
              <h1 className="srms-dev-header__title">SIX MINDS IN ONE ORBIT</h1>
              <p className="srms-dev-header__tagline">
                Different minds. Distinct expertise. One shared mission: building a
                more secure academic world.
              </p>
            </div>

            <div className="srms-dev-header__meta">
              <span className="srms-dev-roster-pill">
                <span className="srms-dev-roster-pill__dot" aria-hidden="true" />
                <span>{DEVELOPER_PROFILES.length} Student Developers · 1 TA Mentor</span>
              </span>
            </div>
          </header>

          {/* Bounded Near-Black Orbital Universe Showcase */}
          <OrbitalUniverseStage
            selectedDeveloperId={selectedDeveloperId}
            reducedMotion={reducedMotion}
            coarsePointer={coarsePointer}
            onSelectDeveloper={handleSelectDeveloper}
          />
        </>
      ) : (
        <DeveloperProfileStage
          key={selectedDeveloper.id}
          developer={selectedDeveloper}
          originOffset={selectedOrigin}
          reducedMotion={reducedMotion}
          onBackToUniverse={handleBackToUniverse}
          onSwitchDeveloper={handleSwitchDeveloper}
        />
      )}
    </div>
  );
}
