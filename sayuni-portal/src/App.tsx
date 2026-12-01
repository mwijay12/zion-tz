import { useState, useEffect, lazy, Suspense } from 'react';
import { Header } from './components/Header';
import { MobileNav } from './components/MobileNav';
import { Dashboard } from './components/Dashboard';

import type { UserRole, Language, FinancialRecord, FinancialProject, ChurchExpense, JumuiyaReport, JumuiyaGroup } from './types';
import { AuthService, type PortalUser } from './services/authService';
import { PrivacyAnalyticsService } from './services/privacyAnalyticsService';
import { FirebaseChurchService } from './services/firebaseChurchService';
import { churchSync } from './services/churchSyncService';
import { loadStored, saveStored, STORAGE_KEYS } from './utils/storage';
import { AuthModal } from './components/AuthModal';
import { ErrorBoundary } from './components/ui/ErrorBoundary';
import { BootSplash } from './components/ui/BootSplash';
/**
 * Module-level code splitting.
 *
 * The portal used to ship one 1.65 MB bundle, so a leader on a slow mobile
 * connection waited for the Bible reader and the certificate/JSPDF tooling
 * before seeing the dashboard. Only the dashboard, chrome and auth modal are
 * eager now; each office loads on first visit and is cached afterwards.
 */
const ChurchHealth = lazy(() => import('./components/ChurchHealth').then(m => ({ default: m.ChurchHealth })));
const FinanceModule = lazy(() => import('./components/FinanceModule').then(m => ({ default: m.FinanceModule })));
const JumuiyaModule = lazy(() => import('./components/JumuiyaModule').then(m => ({ default: m.JumuiyaModule })));
const CertificateStudio = lazy(() => import('./components/CertificateStudio').then(m => ({ default: m.CertificateStudio })));
const BibleReader = lazy(() => import('./components/BibleReader').then(m => ({ default: m.BibleReader })));
const DailyDevotional = lazy(() => import('./components/DailyDevotional').then(m => ({ default: m.DailyDevotional })));
const MembersModule = lazy(() => import('./components/MembersModule').then(m => ({ default: m.MembersModule })));
const PastorsPortal = lazy(() => import('./components/PastorsPortal').then(m => ({ default: m.PastorsPortal })));
const SecretaryPortal = lazy(() => import('./components/SecretaryPortal').then(m => ({ default: m.SecretaryPortal })));
const EldersPortal = lazy(() => import('./components/EldersPortal').then(m => ({ default: m.EldersPortal })));
const ChoirPortal = lazy(() => import('./components/ChoirPortal').then(m => ({ default: m.ChoirPortal })));
const DepartmentsPortal = lazy(() => import('./components/DepartmentsPortal').then(m => ({ default: m.DepartmentsPortal })));
const DeaconsPortal = lazy(() => import('./components/DeaconsPortal').then(m => ({ default: m.DeaconsPortal })));
const MediaContentStudio = lazy(() => import('./components/MediaContentStudio').then(m => ({ default: m.MediaContentStudio })));
const LeadershipAnalyticsView = lazy(() => import('./components/LeadershipAnalyticsView').then(m => ({ default: m.LeadershipAnalyticsView })));

/** Workspace placeholder shown while an office chunk downloads. */
const ModuleFallback = ({ isSw }: { isSw: boolean }) => (
  <div className="church-card" style={{ padding: '1.6rem' }} aria-busy="true" aria-live="polite">
    <div className="ui-skeleton" style={{ height: '18px', width: '38%', marginBottom: '0.85rem' }} />
    <div className="ui-skeleton" style={{ height: '11px', width: '64%', marginBottom: '1.4rem' }} />
    <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fit, minmax(180px, 1fr))', gap: '0.9rem' }}>
      {[0, 1, 2, 3].map((index) => (
        <div key={index} className="ui-skeleton" style={{ height: '74px' }} />
      ))}
    </div>
    <div className="ui-skeleton" style={{ height: '120px', marginTop: '1.1rem' }} />
    <p style={{ marginTop: '0.9rem', fontSize: '0.78rem', color: 'var(--text-muted)' }}>
      {isSw ? 'Inapakia moduli…' : 'Loading module…'}
    </p>
  </div>
);

import { 
  CHURCH_PROFILE, 
  INITIAL_FINANCES, 
  INITIAL_PROJECTS, 
  INITIAL_EXPENSES, 
  INITIAL_JUMUIYA_GROUPS, 
  INITIAL_JUMUIYA_REPORTS 
} from './data/mockData';

export function App() {
  const [currentUser, setCurrentUser] = useState<PortalUser | null>(null);
  const [authReady, setAuthReady] = useState<boolean>(false);
  const [showAuthModal, setShowAuthModal] = useState<boolean>(true);
  const [activeTab, setActiveTab] = useState<string>('dashboard');
  const [userRole, setUserRole] = useState<UserRole>('guest');
  const [language, setLanguage] = useState<Language>('sw');
  const [isDarkMode, setIsDarkMode] = useState<boolean>(false);
  const [analyticsSubTab, setAnalyticsSubTab] = useState<'telemetry' | 'operations'>('telemetry');
  const isSw = language === 'sw';

  useEffect(() => {
    const unsubscribe = AuthService.onAuthChange((user) => {
      setCurrentUser(user);
      setUserRole(user?.role || 'guest');
      if (user) setShowAuthModal(false);
      setAuthReady(true);
    });

    return unsubscribe;
  }, []);

  useEffect(() => {
    PrivacyAnalyticsService.recordEvent('app_launch');
  }, []);

  // Leadership names & photo live in Cloud Firestore, not in one browser's
  // localStorage. Every signed-in leader device now renders the same profile.
  useEffect(() => {
    return FirebaseChurchService.subscribeToLeadership((data) => {
      churchSync.applyCloudLeadership(data);
    });
  }, []);

  // Shared Application State
  const [finances, setFinances] = useState<FinancialRecord[]>(() => loadStored(STORAGE_KEYS.finances, INITIAL_FINANCES));
  const [projects, setProjects] = useState<FinancialProject[]>(() => loadStored(STORAGE_KEYS.projects, INITIAL_PROJECTS));
  const [expenses, setExpenses] = useState<ChurchExpense[]>(() => loadStored(STORAGE_KEYS.expenses, INITIAL_EXPENSES));
  const [groups] = useState<JumuiyaGroup[]>(INITIAL_JUMUIYA_GROUPS);
  const [reports, setReports] = useState<JumuiyaReport[]>(() => loadStored(STORAGE_KEYS.jumuiyaReports, INITIAL_JUMUIYA_REPORTS));

  // Dark Mode & Automatic Church Vault Backup
  useEffect(() => {
    if (isDarkMode) {
      document.documentElement.setAttribute('data-theme', 'dark');
    } else {
      document.documentElement.removeAttribute('data-theme');
    }

    // Trigger automatic daily vault snapshot
    import('./services/churchDataBackupService').then(({ ChurchDataBackupService }) => {
      ChurchDataBackupService.performAutoBackup();
    }).catch(() => {});
  }, [isDarkMode]);

  useEffect(() => {
    saveStored(STORAGE_KEYS.finances, finances);
  }, [finances]);

  useEffect(() => {
    saveStored(STORAGE_KEYS.projects, projects);
  }, [projects]);

  useEffect(() => {
    saveStored(STORAGE_KEYS.expenses, expenses);
  }, [expenses]);

  useEffect(() => {
    saveStored(STORAGE_KEYS.jumuiyaReports, reports);
  }, [reports]);

  const totalIncome = finances.reduce((acc, curr) => acc + curr.amount, 0);

  const handleLogout = () => {
    void AuthService.logout();
    setCurrentUser(null);
    setUserRole('guest');
    setShowAuthModal(true);
  };

  const handleLoginSuccess = (user: PortalUser) => {
    setCurrentUser(user);
    setUserRole(user.role);
    setShowAuthModal(false);
  };

  if (!authReady) {
    // Was a single line of grey text. Now the church mark over the silk, which
    // also pre-warms the same surface the sign-in screen uses, so arriving at
    // the login form is a fade rather than a flash of white.
    return (
      <BootSplash
        title={isSw ? 'Sayuni Jerusalem' : 'Zion Jerusalem'}
        subtitle={isSw ? 'Inafungua portal ya viongozi' : 'Opening the leadership portal'}
        initials="ZJ"
      />
    );
  }

  if (!currentUser) {
    return <AuthModal language={language} onLoginSuccess={handleLoginSuccess} />;
  }

  const canViewActiveTab = AuthService.canAccessTab(currentUser, activeTab);

  return (
    <div className="portal-root">
      {/* Keyboard users should not have to tab through 14 nav items first. */}
      <a href="#portal-main" className="skip-to-content">
        {isSw ? 'Ruka hadi maudhui' : 'Skip to content'}
      </a>
      {/* NOTE: the demo notice is rendered INSIDE .portal-main-area, not here.
          .portal-root is a flex row; an in-flow child here becomes a full-height
          flex column that pushes the whole workspace off-screen. */}
      {/* App Header Navigation (Sidebar + Topbar) */}
      <Header
        activeTab={activeTab}
        setActiveTab={setActiveTab}
        language={language}
        setLanguage={setLanguage}
        isDarkMode={isDarkMode}
        setIsDarkMode={setIsDarkMode}
        currentUser={currentUser}
        onLogout={handleLogout}
        onOpenLogin={() => setShowAuthModal(true)}
      />

      {/* Main Workspace Canvas */}
      <div className="portal-content-wrap">
        <main className="portal-main-area" id="portal-main" tabIndex={-1}>
        {currentUser.isDemo && (
          <div className="portal-demo-banner" role="status">
            <span className="portal-demo-badge">DEMO</span>
            <span className="portal-demo-banner-text">
              {isSw
                ? 'Akaunti ya majaribio: data ni sampuli tu, haihifadhiwi kwenye wingu. Ingia na akaunti halisi ya Firebase kwa data halisi.'
                : 'Local demo session: sample data only, nothing is saved to the cloud. Use a real Firebase account for live data.'}
            </span>
          </div>
        )}
        {canViewActiveTab ? (
          <ErrorBoundary
            key={activeTab}
            resetKey={activeTab}
            language={language}
            moduleName={activeTab}
          >
            <Suspense fallback={<ModuleFallback isSw={isSw} />}>
        {activeTab === 'dashboard' && (
          <Dashboard
            language={language}
            userRole={userRole}
            setActiveTab={setActiveTab}
            projects={projects}
            recentReports={reports}
            totalIncome={totalIncome}
          />
        )}

        {activeTab === 'analytics' && (
          <div style={{ display: 'flex', flexDirection: 'column', gap: '1.25rem' }}>
            <div style={{ display: 'flex', gap: '0.65rem', flexWrap: 'wrap' }}>
              <button
                onClick={() => setAnalyticsSubTab('telemetry')}
                style={{
                  padding: '0.55rem 1.15rem',
                  borderRadius: '20px',
                  border: analyticsSubTab === 'telemetry' ? '2px solid #0D52CD' : '1px solid var(--border-color)',
                  backgroundColor: analyticsSubTab === 'telemetry' ? 'rgba(13, 82, 205, 0.12)' : 'var(--surface)',
                  color: analyticsSubTab === 'telemetry' ? '#0D52CD' : 'var(--text-main)',
                  fontWeight: 700,
                  fontSize: '0.85rem',
                  cursor: 'pointer'
                }}
              >
                {isSw ? 'Takwimu za Kiroho & Faragha' : 'Spiritual Pulse & Privacy'}
              </button>
              <button
                onClick={() => setAnalyticsSubTab('operations')}
                style={{
                  padding: '0.55rem 1.15rem',
                  borderRadius: '20px',
                  border: analyticsSubTab === 'operations' ? '2px solid #0D52CD' : '1px solid var(--border-color)',
                  backgroundColor: analyticsSubTab === 'operations' ? 'rgba(13, 82, 205, 0.12)' : 'var(--surface)',
                  color: analyticsSubTab === 'operations' ? '#0D52CD' : 'var(--text-main)',
                  fontWeight: 700,
                  fontSize: '0.85rem',
                  cursor: 'pointer'
                }}
              >
                {isSw ? 'Afya ya Kiutawala, Fedha & Jumuiya' : 'Church Operations & Finance Health'}
              </button>
            </div>

            {analyticsSubTab === 'telemetry' ? (
              <LeadershipAnalyticsView language={language} reports={reports} />
            ) : (
              <ChurchHealth
                language={language}
                reports={reports}
                finances={finances}
                expenses={expenses}
                projects={projects}
                groups={groups}
              />
            )}
          </div>
        )}

        {activeTab === 'media_studio' && (
          <MediaContentStudio language={language} currentUser={currentUser} />
        )}

        {activeTab === 'pastor_portal' && (
          <PastorsPortal
            language={language}
            recentReports={reports}
          />
        )}

        {activeTab === 'secretary_portal' && (
          <SecretaryPortal
            language={language}
            reports={reports}
            groups={groups}
            setActiveTab={setActiveTab}
          />
        )}

        {activeTab === 'elders_portal' && (
          <EldersPortal
            language={language}
          />
        )}

        {activeTab === 'deacons_portal' && (
          <DeaconsPortal
            language={language}
          />
        )}

        {activeTab === 'choir_portal' && (
          <ChoirPortal
            language={language}
            currentUser={currentUser}
          />
        )}

        {activeTab === 'departments_portal' && (
          <DepartmentsPortal
            language={language}
          />
        )}

        {activeTab === 'finance' && (
          <FinanceModule
            language={language}
            userRole={userRole}
            finances={finances}
            setFinances={setFinances}
            projects={projects}
            setProjects={setProjects}
            expenses={expenses}
            setExpenses={setExpenses}
          />
        )}

        {activeTab === 'jumuiya' && (
          <JumuiyaModule
            language={language}
            userRole={userRole}
            groups={groups}
            reports={reports}
            setReports={setReports}
            setFinances={setFinances}
          />
        )}

        {activeTab === 'certificates' && (
          <CertificateStudio
            language={language}
            userRole={userRole}
          />
        )}

        {activeTab === 'bible' && (
          <BibleReader
            language={language}
            userRole={userRole}
          />
        )}

        {activeTab === 'devotional' && (
          <DailyDevotional
            language={language}
            userRole={userRole}
          />
        )}

        {activeTab === 'members' && (
          <MembersModule
            language={language}
            userRole={userRole}
            currentUser={currentUser}
          />
        )}
            </Suspense>
          </ErrorBoundary>
        ) : (
          <div className="church-card" style={{ padding: '2.5rem', textAlign: 'center', maxWidth: '620px', margin: '2rem auto' }}>
            <h2 style={{ fontFamily: 'var(--font-cinzel)', fontSize: '1.5rem', fontWeight: 800, color: 'var(--text-headline)', marginBottom: '0.6rem' }}>
              {isSw ? 'Huna Ruhusa ya Kufikia Sehemu Hii' : 'Access Denied'}
            </h2>
            <p style={{ color: 'var(--text-muted)', lineHeight: 1.6, marginBottom: '1.25rem' }}>
              {isSw
                ? 'Wadhifa wako hauruhusu kufungua moduli hii. Wasiliana na msimamizi wa mfumo kama unahitaji ruhusa.'
                : 'Your role does not allow access to this module. Contact the system administrator if you need access.'}
            </p>
            <button onClick={() => setActiveTab('dashboard')} className="btn-primary">
              {isSw ? 'Rudi Dashibodi' : 'Back to Dashboard'}
            </button>
          </div>
        )}
        </main>

        {/* Ultra-Premium Minimalist Footer */}
        <footer className="no-print portal-sleek-footer">
          <div className="portal-footer-inner">
            <div className="portal-footer-brand">
              <div className="portal-footer-pill">
                <span className="footer-status-dot" />
                <span>Zion Jerusalem • Sayuni Hekalu Kuu</span>
              </div>
              <p className="portal-footer-motto">{CHURCH_PROFILE.motto}</p>
            </div>
            <div className="portal-footer-actions">
              <span className="portal-footer-meta">
                {CHURCH_PROFILE.location} • {CHURCH_PROFILE.phone} • © {new Date().getFullYear()}
              </span>
            </div>
          </div>
        </footer>
      </div>

      {/* Mobile Bottom Navigation */}
      <MobileNav
        activeTab={activeTab}
        setActiveTab={setActiveTab}
        language={language}
        userRole={userRole}
        currentUser={currentUser}
      />

      {/* Liturgical Authentication Modal */}
      {showAuthModal && (
        <AuthModal
          language={language}
          onLoginSuccess={handleLoginSuccess}
          onClose={() => setShowAuthModal(false)}
        />
      )}
    </div>
  );
}

export default App;
