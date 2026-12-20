import {
  ALL_ORBIT_MEMBERS,
  type DeveloperProfile,
} from "../../data/developers";
import {
  ArrowLeftIcon,
  ArrowUpRightIcon,
  AwardIcon,
  LayersIcon,
  ShieldCheckIcon,
  SparklesIcon,
} from "../common/Icons";
import { ContributionOrbitGraph } from "./ContributionOrbitGraph";
import { DeveloperOrbMedia } from "./DeveloperOrbMedia";
import type { OrbScreenOffset } from "./OrbitalUniverseStage";

interface DeveloperProfileStageProps {
  developer: DeveloperProfile;
  originOffset: OrbScreenOffset;
  reducedMotion: boolean;
  onBackToUniverse: () => void;
  onSwitchDeveloper: (developerId: string) => void;
}

export function DeveloperProfileStage({
  developer,
  originOffset,
  reducedMotion,
  onBackToUniverse,
  onSwitchDeveloper,
}: DeveloperProfileStageProps) {
  return (
    <section
      key={developer.id}
      className={`srms-dev-profile${developer.isTa ? " srms-dev-profile--ta" : ""}${developer.isLead ? " srms-dev-profile--lead" : ""}${reducedMotion ? " srms-dev-profile--reduced" : ""}`}
      style={
        {
          "--srms-dev-glow-rgb": developer.orbit.glowRgb,
          "--srms-dev-rim": developer.orbit.rimTint,
        } as React.CSSProperties
      }
      aria-label={`${developer.fullName} profile`}
    >
      {/* Contextual Top Return Bar */}
      <div className="srms-dev-profile__nav">
        <button
          type="button"
          className="srms-dev-back-btn"
          onClick={onBackToUniverse}
        >
          <ArrowLeftIcon width={15} height={15} />
          <span>Back to Orbital Universe</span>
          <kbd className="srms-dev-kbd" aria-hidden="true">
            Esc
          </kbd>
        </button>

        <div className="srms-dev-focus-pill">
          {developer.isTa ? (
            <AwardIcon width={14} height={14} />
          ) : (
            <ShieldCheckIcon width={14} height={14} />
          )}
          <span>{developer.focusLabel}</span>
        </div>
      </div>

      {/* Split Hero: Identity Card + Interactive Contribution Orbit Graph */}
      <div className="srms-dev-profile__hero">
        <div className="srms-dev-profile__identity">
          <div className="srms-dev-profile__badges">
            <span
              className={`srms-dev-role-pill${developer.isTa ? " srms-dev-role-pill--ta" : ""}`}
            >
              <SparklesIcon width={12} height={12} />
              <span>{developer.role}</span>
            </span>
            {developer.isLead ? (
              <span className="srms-dev-lead-badge">Featured Team Leader</span>
            ) : null}
          </div>

          <h2 className="srms-dev-profile__name">{developer.fullName}</h2>
          <p className="srms-dev-profile__intro">{developer.intro}</p>

          {developer.expertise.length > 0 ? (
            <div className="srms-dev-profile__block">
              <h3 className="srms-dev-section-label">Main Expertise</h3>
              <div className="srms-dev-tag-row">
                {developer.expertise.map((skill) => (
                  <span key={skill} className="srms-dev-tag srms-dev-tag--expertise">
                    {skill}
                  </span>
                ))}
              </div>
            </div>
          ) : null}

          {developer.technologies.length > 0 ? (
            <div className="srms-dev-profile__block">
              <h3 className="srms-dev-section-label">
                Technologies &amp; Security Concepts
              </h3>
              <div className="srms-dev-tag-row">
                {developer.technologies.map((tech) => (
                  <span key={tech} className="srms-dev-tag srms-dev-tag--tech">
                    {tech}
                  </span>
                ))}
              </div>
            </div>
          ) : null}

          {developer.links.length > 0 ? (
            <div className="srms-dev-profile__block">
              <h3 className="srms-dev-section-label">Verified Links</h3>
              <div className="srms-dev-links-row">
                {developer.links.map((link) => (
                  <a
                    key={link.url}
                    href={link.url}
                    target="_blank"
                    rel="noopener noreferrer"
                    className="srms-dev-ext-link"
                  >
                    <span>{link.label}</span>
                    <span className="srms-dev-ext-link__handle">{link.handle}</span>
                    <ArrowUpRightIcon width={13} height={13} />
                  </a>
                ))}
              </div>
            </div>
          ) : null}

          {developer.mentorNote ? (
            <div className="srms-dev-mentor-note">
              <h3 className="srms-dev-section-label">Mentorship Role</h3>
              <p className="srms-dev-mentor-note__text">{developer.mentorNote}</p>
            </div>
          ) : null}
        </div>

        {/* Interactive Contribution Orbit Graph Card */}
        <div className="srms-dev-profile__orbit-card">
          <div className="srms-dev-profile__orbit-header">
            <span className="srms-dev-section-label">
              {developer.isTa ? "Mentored Team Constellation" : "Contribution Orbit Graph"}
            </span>
            <span className="srms-dev-profile__orbit-sub">
              Hover or select a node to inspect
            </span>
          </div>

          <ContributionOrbitGraph
            developer={developer}
            originOffset={originOffset}
            reducedMotion={reducedMotion}
            onSwitchDeveloper={onSwitchDeveloper}
          />
        </div>
      </div>

      {/* Documented SRMS Contributions Grid (rendered only for verified contribution entries) */}
      {developer.contributions.length > 0 ? (
        <div className="srms-dev-profile__contributions">
          <div className="srms-dev-profile__section-head">
            <LayersIcon width={15} height={15} />
            <h3 className="srms-dev-section-label">Key SRMS Project Contributions</h3>
          </div>

          <div className="srms-dev-contrib-grid">
            {developer.contributions.map((item, idx) => (
              <article
                key={item.id}
                className="srms-dev-contrib-card"
                style={{ "--srms-dev-card-delay": `${idx * 55}ms` } as React.CSSProperties}
              >
                <span className="srms-dev-contrib-card__category">{item.category}</span>
                <h4 className="srms-dev-contrib-card__title">{item.title}</h4>
                <p className="srms-dev-contrib-card__desc">{item.description}</p>
                <p className="srms-dev-contrib-card__ref">{item.reference}</p>
              </article>
            ))}
          </div>
        </div>
      ) : null}

      {/* Bottom Teammate Orbit Switcher */}
      <nav className="srms-dev-switcher" aria-label="Switch developer profile">
        <span className="srms-dev-switcher__label">Explore another orbit</span>
        <div className="srms-dev-switcher__pills">
          {ALL_ORBIT_MEMBERS.map((member) => {
            const isCurrent = member.id === developer.id;
            return (
              <button
                key={member.id}
                type="button"
                className={`srms-dev-switch-pill${member.isTa ? " srms-dev-switch-pill--ta" : ""}${isCurrent ? " srms-dev-switch-pill--active" : ""}`}
                aria-current={isCurrent ? "page" : undefined}
                onClick={() => {
                  if (!isCurrent) onSwitchDeveloper(member.id);
                }}
              >
                <span className="srms-dev-switch-pill__avatar" aria-hidden="true">
                  <DeveloperOrbMedia
                    photoUrl={member.photoUrl}
                    initial={member.initial}
                    alt=""
                    imgClassName="srms-dev-switch-pill__photo"
                    initialClassName="srms-dev-switch-pill__initial"
                  />
                </span>
                <span>{member.shortName}</span>
              </button>
            );
          })}
        </div>
      </nav>
    </section>
  );
}
