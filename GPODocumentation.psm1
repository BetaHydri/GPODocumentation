#Requires -Version 5.1

# Reusable "tool" functions for the GPO documentation solution.
# Orchestration lives in New-GPODocumentation.ps1. The file is intentionally ASCII only (PS 5.1 safe);
# German umlauts in generated HTML are written as HTML entities.

Set-StrictMode -Version 3.0

$script:GpoDocCss = @'
:root { --ink: #1f2933; --muted: #697586; --line: #dde3ea; --bg: #f4f6f9; --card: #fff; --acc: #1565c0; --ok: #2e7d32; --warn: #b26a00; --bad: #c62828; }
* { box-sizing: border-box; }
body { font-family: 'Segoe UI', Arial, sans-serif; margin: 0; background: var(--bg); color: var(--ink); line-height: 1.5; font-size: 15px; }
main.wrap { max-width: 1400px; margin: 0 auto; padding: 18px 28px 56px; }
a { color: var(--acc); text-decoration: none; }
a:hover { text-decoration: underline; }
h1 { margin: 12px 0 6px; padding: 20px 26px; border-radius: 12px; color: #fff; font-size: 26px; font-weight: 600;
  background: linear-gradient(135deg, #0b3d6e, #1565c0); -webkit-print-color-adjust: exact; print-color-adjust: exact; }
h2 { margin: 36px 0 12px; padding-left: 12px; font-size: 20px; border-left: 5px solid var(--acc); }
h3 { margin: 18px 0 6px; font-size: 16px; }
table { border-collapse: separate; border-spacing: 0; margin: .5em 0 1.2em 0; background: var(--card); border: 1px solid var(--line); border-radius: 10px; overflow: hidden; box-shadow: 0 1px 2px rgba(0, 0, 0, .05); max-width: 100%; }
th, td { padding: 6px 12px; text-align: left; vertical-align: top; font-size: 90%; overflow-wrap: anywhere; border-bottom: 1px solid var(--line); }
tr:last-child > td { border-bottom: 0; }
table.compact { table-layout: fixed; width: 100%; }
.val { display: block; color: #444; font-family: Consolas, monospace; font-size: 90%; }
th { background: #eef2f7; font-weight: 600; border-bottom: 2px solid var(--line); white-space: nowrap; }
tr:hover > td { background: #f8fafc; }
td.k { background: #f6f8fa; font-weight: 600; white-space: nowrap; }
.muted { color: var(--muted); }
.small { font-size: 85%; }
.todo { color: var(--warn); font-style: italic; }
.badge { display: inline-block; padding: 0 9px; border-radius: 10px; font-size: 80%; font-weight: 600; background: #e6eaf0; color: #44505c; white-space: nowrap; }
.warn { background: #fde7e9; color: #b71c1c; }
.ok { background: #e3f4e4; color: #1b5e20; }
.finding { background: #fff8e1; border-left: 4px solid #e69500; padding: 6px 12px; margin: 4px 0; border-radius: 0 6px 6px 0; }
.finding.ok, .ok.finding { background: #e3f4e4; border-left-color: var(--ok); }
details { margin: .4em 0; border: 1px solid var(--line); border-radius: 8px; padding: .25em .9em; background: var(--card); }
details > details { box-shadow: none; }
summary { cursor: pointer; font-weight: 600; padding: 5px 0; }
pre { background: #f0f3f7; padding: .7em .9em; overflow-x: auto; border-radius: 8px; }
.cards { display: grid; grid-template-columns: repeat(auto-fit, minmax(150px, 1fr)); gap: 12px; margin: 14px 0 18px; }
.cards span { display: block; padding: 12px 16px; background: var(--card); border: 1px solid var(--line); border-top: 4px solid var(--acc); border-radius: 10px; box-shadow: 0 1px 2px rgba(0, 0, 0, .05); color: var(--muted); font-size: 90%; }
.cards span.warn { border-top-color: var(--bad); background: var(--card); color: var(--muted); }
.cards b { font-size: 190%; display: block; color: var(--ink); line-height: 1.2; }
.links { margin: 6px 0 4px; }
.links a, .links .chip { display: inline-block; margin: 0 6px 6px 0; padding: 3px 12px; background: var(--card); border: 1px solid var(--line); border-radius: 14px; font-size: 85%; }
.links a:hover { background: #eef2f7; text-decoration: none; }
.toolbar { margin: 8px 0 4px; }
.toolbar input { padding: 6px 12px; min-width: 260px; border: 1px solid var(--line); border-radius: 16px; font: inherit; }
@media print { body { background: #fff; } main.wrap { padding: 0; } table { box-shadow: none; } details { break-inside: avoid; } .toolbar, .links { display: none; } }
'@

# Language of the generated pages and finding texts (de or en); set by the public commands for the time of a run.
$script:ReportLanguage = 'de'

$script:MetadataColumns = @(
    'GpoId', 'GpoName', 'Verantwortlicher', 'Zweck', 'BetroffeneSysteme', 'BetroffeneBenutzergruppen',
    'BetroffeneComputer', 'Nebenwirkungen', 'Abhaengigkeiten', 'Testumgebung', 'Testdatum', 'Tester',
    'FreigabeDurch', 'RollbackHinweis'
)

# Documentation template layout: categories shown per scope, in this order.
$script:TemplateCategory = [ordered]@{
    Computer = @('Windows-Einstellungen', 'Sicherheitseinstellungen', 'Administrative Vorlagen', 'Registry-Werte',
        'Softwareinstallation', 'Skripts')
    User     = @('Windows-Einstellungen', 'Administrative Vorlagen', 'Registry-Werte', 'Ordnerumleitung', 'Skripts')
}

# Texts of the generated pages, finding texts and labels. Values with entities are HTML; the others are plain text.
# Both languages must have the same keys (a test checks it). Read with Get-GPOText.
$script:GpoText = @{
    de = @{
        HtmlLang = 'de'; DateFormat = 'dd.MM.yyyy HH:mm'
        NoEntries = 'Keine Eintr&auml;ge.'; Yes = 'Ja'; No = 'Nein'
        ChangeType = @{
            Initial = 'Dokumentation erstellt'; GpoAdded = 'GPO hinzugef&uuml;gt'; GpoRemoved = 'GPO entfernt'
            GpoNotVisible = 'GPO nicht mehr sichtbar'; GpoRenamed = 'GPO umbenannt'; SettingsChanged = 'Einstellungen ge&auml;ndert'
            StatusChanged = 'Status ge&auml;ndert'; WmiFilterChanged = 'WMI-Filter ge&auml;ndert'; LinkAdded = 'Verkn&uuml;pfung hinzugef&uuml;gt'
            LinkRemoved = 'Verkn&uuml;pfung entfernt'; LinkChanged = 'Verkn&uuml;pfung ge&auml;ndert'; InheritanceChanged = 'Vererbungsblockade ge&auml;ndert'
        }
        GpoStatus = @{
            AllSettingsEnabled = 'Aktiv'; AllSettingsDisabled = 'Deaktiviert'
            ComputerSettingsDisabled = 'Aktiv (Computerkonfiguration deaktiviert)'; UserSettingsDisabled = 'Aktiv (Benutzerkonfiguration deaktiviert)'
        }
        Category = @{
            'Windows-Einstellungen' = 'Windows-Einstellungen'; 'Sicherheitseinstellungen' = 'Sicherheitseinstellungen'
            'Administrative Vorlagen' = 'Administrative Vorlagen'; 'Registry-Werte' = 'Registry-Werte'
            'Softwareinstallation' = 'Softwareinstallation'; 'Skripts' = 'Skripts'; 'Ordnerumleitung' = 'Ordnerumleitung'; 'Einstellungen (Preferences)' = 'Einstellungen (Preferences)'
        }
        Action = @{ C = 'Erstellen'; R = 'Ersetzen'; U = 'Aktualisieren'; D = ('L{0}schen' -f [char]0xF6) }
        FindUnlinked = 'Die GPO ist mit keiner Dom&auml;ne, OU oder Site verkn&uuml;pft.'
        FindAllLinksDisabled = 'Alle Verkn&uuml;pfungen der GPO sind deaktiviert.'
        FindAllSettingsDisabled = 'Die GPO ist vollst&auml;ndig deaktiviert.'
        FindReportFailed = 'Der GPO-Report konnte nicht gelesen werden, der Inhalt ist unbekannt.'
        FindSettingsNotShown = 'Die GPO enth&auml;lt Einstellungen einer Erweiterung, die der GPO-Report nicht darstellt (z.&nbsp;B. Citrix oder eine andere Drittanbieter-Erweiterung). Die Einstellungen werden weder dokumentiert noch verglichen; die GPO gilt nicht als leer. Bitte mit dem Werkzeug des Herstellers pr&uuml;fen.'
        FindEmptyLinked = 'Die GPO ist verkn&uuml;pft, enth&auml;lt aber keine konfigurierten Einstellungen (wirkungslos).'
        FindEmpty = 'Die GPO enth&auml;lt keine konfigurierten Einstellungen.'
        FindVersionMismatch = 'AD- und SYSVOL-Version weichen ab (Replikationsproblem m&ouml;glich).'
        FindNoApplyPermission = 'Kein Konto besitzt das Recht &quot;Gruppenrichtlinie anwenden&quot;.'
        FindNoAuthUsersRead = 'Weder &quot;Authenticated Users&quot; noch &quot;Domain Computers&quot; haben Leserecht; Benutzerrichtlinien werden seit MS16-072 nicht mehr angewendet.'
        FindNonAdminEdit = 'Nicht-administrative Konten{0} d&uuml;rfen die GPO bearbeiten: {1}'
        FindOwnDomainScope = ' der eigenen Dom&auml;ne'
        FindForeignEdit = 'Konten oder Gruppen aus anderen Dom&auml;nen d&uuml;rfen die GPO bearbeiten (delegiert, z.&nbsp;B. aus einer Admin-Dom&auml;ne; das kann beabsichtigt sein, bitte die Delegierung pr&uuml;fen): {0}'
        FindUnknownTrustee = 'Die ACL enth&auml;lt {0} nicht aufl&ouml;sbare SID(s) (gel&ouml;schte Konten oder Gruppen, Vertrauensstellung nicht erreichbar): {1}'
        FindCpassword = 'In SYSVOL wurde ein cpassword gefunden (MS14-025, mit &ouml;ffentlich bekanntem Schl&uuml;ssel entschl&uuml;sselbar): {0}'
        FindNoComment = 'F&uuml;r die GPO ist kein Kommentar (GPMC: Registerkarte &quot;Kommentar&quot;) gepflegt.'
        FindStale = 'Die GPO wurde seit {0} Tagen nicht ge&auml;ndert (zuletzt {1}).'
        FindDanglingLink = 'Verkn&uuml;pfung auf eine nicht vorhandene oder f&uuml;r das ausf&uuml;hrende Konto nicht lesbare GPO ({0}): {1}'
        UnresolvableSid = '{0} (nicht aufl{1}sbar)'
        ChangedByUnknownDc = 'nicht ermittelbar (originating DC unknown)'; ChangedByUnknown = 'nicht ermittelbar ({0})'
        BackToIndex = '&larr; &Uuml;bersicht'; GpoDocTitle = 'GPO-Dokumentation: '
        NotMaintained = 'nicht gepflegt (GPOMetadata.csv: {0})'; NoCommentMaintained = '- (kein Kommentar gepflegt)'
        LblGpoName = 'Name der GPO'; LblGpoId = 'GPO-ID'; LblComment = 'Kommentar (GPMC)'; LblStatus = 'Status'; LblCreated = 'Erstellt am'
        LblCreatedBy = 'Erstellt von / Owner'; LblModified = 'Zuletzt ge&auml;ndert am'; LblResponsible = 'Verantwortlicher'
        LblVersionAd = 'Version AD (Computer/User)'; LblVersionSysvol = 'Version SYSVOL (Computer/User)'
        H2General = 'Allgemeine Informationen'; H2Link = 'Verkn&uuml;pfung (Scope)'
        ColType = 'Typ'; ColLinkedTo = 'Verkn&uuml;pft mit'; ColLinkOrder = 'Link-Order'; ColEnabled = 'Aktiv'; ColEnforced = 'Durchgesetzt'
        ColStatus = 'Status'
        ColInheritanceBlocked = 'Vererbung am Ziel blockiert'; NotLinked = 'Nicht verkn&uuml;pft.'
        WmiNone = 'Kein'; NotReadable = 'nicht lesbar'; FilterNone = 'Keine'
        LblLinkedOus = 'Verkn&uuml;pfte OU(s)'; LblLinkedDomain = 'Verkn&uuml;pfte Dom&auml;ne'; LblSecurityFiltering = 'Sicherheitsfilterung (anwenden)'
        LblWmiFilter = 'WMI-Filter'; LblEnforcement = 'Durchsetzung aktiviert'; LblInheritanceBlocked = 'Vererbung blockiert (an einem Ziel)'
        H2Config = 'Konfiguration'; SearchSettings = 'Suche in den Einstellungen: '; SearchSettingsPlaceholder = 'Einstellung, Wert, Kommentar ...'; JsHits = ' Treffer'
        BadgeEnabled = 'aktiviert'; BadgeDisabled = 'deaktiviert'; ScopeComputer = 'Computerkonfiguration'; ScopeUser = 'Benutzerkonfiguration'; Policies = 'Richtlinien'
        RegistryNote = 'Registrywerte aus registry.pol (SYSVOL). Zum Nachschlagen z.&nbsp;B. auf https://gpsearch.azurewebsites.net/ nach Schl&uuml;ssel oder Wertname suchen.'
        ColHive = 'Hive'; ColKey = 'Schl&uuml;ssel'; ColValueName = 'Wertname'; ColTypeAction = 'Typ / Aktion'; ColData = 'Daten'
        ColSetting = 'Einstellung'; ColValue = 'Wert'; ColComment = 'Kommentar'; NotConfigured = 'Nicht konfiguriert.'
        AllSettingsDetail = 'Alle Einstellungen im Detail: '; NativeReport = 'Nativer GPO-Report (HTML)'
        NoReport = 'kein Report vorhanden'; ReportFailedPrefix = 'GPO-Report konnte nicht erzeugt werden: '
        H2Purpose = 'Zweck der Richtlinie'; FromAdDescription = '(aus AD-Beschreibung)'; LblPurpose = 'Zweck / gel&ouml;stes Problem'; LblAffectedSystems = 'Betroffene Systeme'
        H2Impact = 'Auswirkungen'; LblAffectedLinkTargets = 'Betroffene Verkn&uuml;pfungsziele (aktive Links)'; LblAffectedUserGroups = 'Betroffene Benutzergruppen'
        LblAffectedComputers = 'Betroffene Computer'; LblSideEffects = 'M&ouml;gliche Nebenwirkungen'; LblDependencies = 'Abh&auml;ngigkeiten zu anderen GPOs'
        H2Test = 'Test und Freigabe'; LblTestEnv = 'Testumgebung'; LblTestDate = 'Testdatum'; LblTester = 'Tester'; LblApprovedBy = 'Freigabe durch'
        H2Changes = '&Auml;nderungen (Change Log)'; ColDate = 'Datum'; ColChange = '&Auml;nderung'; ColDetails = 'Details'; ColRecordedBy = 'Erstellt von'
        ColChangedPerAd = 'Ge&auml;ndert (laut AD)'; NoChanges = 'Keine &Auml;nderungen seit Beginn der Dokumentation erkannt.'
        H2Rollback = 'Wiederherstellung / Rollback'; LblBackup = 'Backup vorhanden'; LblBackupPath = 'Speicherort des Backups'; LblBackupId = 'Backup-ID'; LblNote = 'Hinweis'
        RollbackDisable = 'GPO komplett deaktivieren'; RollbackRemoveLink = 'Verknuepfung entfernen'; RollbackRestore = 'Aus Backup wiederherstellen'
        RollbackSteps = 'Schritte zur Deaktivierung / Wiederherstellung:'
        CreatedOn = 'Erstellt am '; CreatedByUser = 'Erstellt von '; H2Scope = 'Scope dieser Dokumentation'
        CardGpos = 'GPOs'; CardUnlinked = 'nicht verkn&uuml;pft'; CardDisabled = 'deaktiviert'; CardFindings = 'mit Hinweisen'; CardTargets = 'Verkn&uuml;pfungsziele mit Links'
        NativeAll = 'Nativer Gesamtreport (alle GPOs)'; FilterLabel = 'Filter: '; FilterPlaceholder = 'GPO, Code, Text ...'
        H2Inventory = 'GPO-Inventar'; ColGpo = 'GPO'; ColLinks = 'Links'; ColOwner = 'Owner'; ColModifiedShort = 'Ge&auml;ndert'; ColFindings = 'Hinweise'
        H2Findings = 'Hinweise'; ColCode = 'Code'; ColFinding = 'Hinweis'
        H2Conflicts = 'Einstellungskonflikte ({0})'
        ConflictsNote = 'Dieselbe Einstellung ist in mehreren wirksamen GPOs desselben Verkn&uuml;pfungsziels (Dom&auml;ne, OU oder Site) mit unterschiedlichen Werten konfiguriert. Es gewinnt die GPO mit der niedrigsten Priorit&auml;tsnummer. Sicherheitsfilterung und WMI-Filter sind nicht ber&uuml;cksichtigt; Skripte, Softwareinstallation und Preferences werden nicht gepr&uuml;ft.'
        H3ConflictPairs = 'Welche GPOs stehen im Konflikt?'; ColPair = 'GPO-Paar'; ColConflicts = 'Konflikte'; H3PairDetails = 'Details je GPO-Paar'
        ScopeComputerShort = 'Computer'; ScopeUserShort = 'Benutzer'
        ColWins = 'Gewinnt'; ColOverridden = '&Uuml;berschrieben'; ColLinkTargets = 'Verkn&uuml;pfungsziele'; MoreConflicts = 'Weitere Konflikte siehe Conflicts.csv.'
        H2Delegations = 'Delegierte Bearbeiten-Rechte ({0})'
        DelegationsNote = 'Konten und Gruppen, die au&szlig;er den Standard-Administratoren GPOs bearbeiten d&uuml;rfen. Identit&auml;ten aus einer anderen Dom&auml;ne (z.&nbsp;B. Admin-Dom&auml;ne) sind oft beabsichtigt. Auff&auml;llig ist es, wenn dieselbe Identit&auml;t viele GPOs bearbeiten darf (mindestens 3 und mindestens die H&auml;lfte aller GPOs).'
        OriginOther = 'andere Dom&auml;ne'; OriginOwn = 'eigene Dom&auml;ne'; XofY = '{0} von {1}'
        ColIdentity = 'Identit&auml;t'; ColOrigin = 'Herkunft'; ColGpoNames = 'GPO-Namen'
        H2Links = 'Verkn&uuml;pfungen und Reihenfolge je Dom&auml;ne, OU und Site'
        LinksNote = 'GPOs k&ouml;nnen nur mit der Dom&auml;ne, mit OUs und mit Sites verkn&uuml;pft werden (nicht mit anderen AD-Containern wie CN=Users). Link-Order 1 = h&ouml;chste Priorit&auml;t innerhalb des Verkn&uuml;pfungsziels. Die effektive Reihenfolge ber&uuml;cksichtigt Enforced und Block Inheritance. Sicherheitsfilterung und WMI-Filter sind je GPO angegeben, aber nicht eingerechnet: ob eine gefilterte GPO auf ein bestimmtes System oder einen Benutzer wirkt, zeigt Get-GPOEffectivePolicy. Site-Links fehlen.'
        BadgeFiltered = 'gefiltert'; BadgeInheritanceBlocked = 'Vererbung blockiert'; BadgeReadError = 'Lesefehler'; LinksSuffix = ' Links'
        H3DirectLinks = 'Direkte Links'; NoDirectLinks = 'Keine direkten Links.'; H3EffectiveOrder = 'Effektive Reihenfolge (1 = gewinnt)'
        ColPrecedence = 'Priorit&auml;t'; ColLinkedAt = 'Verkn&uuml;pft an'; ColFilter = 'Filter'; NoEffective = 'Keine wirksamen GPOs.'
        RunCompareTitle = 'Vergleich zweier GPO-Dokumentationen'; LblDomain = 'Dom&auml;ne'; LblReference = 'Referenz (&auml;lterer Stand)'; LblComparison = 'Vergleich (neuerer Stand)'
        CardGpoChanges = 'GPO-&Auml;nderungen'; CardLinks = 'Verkn&uuml;pfungen'; CardTargetsInheritance = 'Verkn&uuml;pfungsziele / Vererbung'; CardSettings = 'Einstellungen'
        NoChangesBetween = 'Keine &Auml;nderungen zwischen den beiden St&auml;nden.'
        BadgeNew = 'Neu'; BadgeRemoved = 'Entfernt'; BadgeChanged = 'Ge&auml;ndert'
        ColItem = 'Element'; ColBefore = 'Vorher'; ColAfter = 'Nachher'; H2Gpos = 'GPOs'; ColLinkedWith = 'Verkn&uuml;pft mit'
        H2LinkTargets = 'Verkn&uuml;pfungsziele und Vererbung'; ColLinkTarget = 'Verkn&uuml;pfungsziel'; ColArea = 'Bereich'
        CmpSecurityFiltering = 'Sicherheitsfilterung'; CmpSettingsCount = '{0}, {1} Einstellungen'; CmpLinkText = 'Order {0}, Durchgesetzt {1}, Aktiv {2}'
        CompareTitle = 'GPO-Vergleich'; CompareTitleDomain = 'GPO-Vergleich in {0}'; CompareTitleFiles = 'GPO-Vergleich (Dateien)'; CompareTitleServers = 'GPO-Vergleich Server in {0}'
        CmpOnlyRef = 'Nur in Referenz'; CmpOnlyDiff = 'Nur in Vergleich'; CmpDifferent = 'Unterschiedlich'; CmpEqual = 'Gleich'
        LblRef = 'Referenz'; LblCmp = 'Vergleich'; LblCreatedShort = 'Erstellt'
        CardOnlyRef = 'nur in Referenz'; CardOnlyDiff = 'nur in Vergleich'; CardDifferent = 'unterschiedlich'; CardEqual = 'gleich'; NoDifferences = 'Keine Unterschiede gefunden.'
        RunInfoDomain = 'Dokumentierte Dom&auml;ne'; RunInfoForest = 'Forest'; RunInfoDc = 'Domain Controller'
        RunInfoSource = 'Dom&auml;ne ermittelt aus'; RunInfoRunAs = 'Ausgef&uuml;hrt als'; RunInfoRunOn = 'Ausgef&uuml;hrt auf'
    }
    en = @{
        HtmlLang = 'en'; DateFormat = 'yyyy-MM-dd HH:mm'
        NoEntries = 'No entries.'; Yes = 'Yes'; No = 'No'
        ChangeType = @{
            Initial = 'Documentation created'; GpoAdded = 'GPO added'; GpoRemoved = 'GPO removed'
            GpoNotVisible = 'GPO no longer visible'; GpoRenamed = 'GPO renamed'; SettingsChanged = 'Settings changed'
            StatusChanged = 'Status changed'; WmiFilterChanged = 'WMI filter changed'; LinkAdded = 'Link added'
            LinkRemoved = 'Link removed'; LinkChanged = 'Link changed'; InheritanceChanged = 'Inheritance blocking changed'
        }
        GpoStatus = @{
            AllSettingsEnabled = 'Enabled'; AllSettingsDisabled = 'Disabled'
            ComputerSettingsDisabled = 'Enabled (computer configuration disabled)'; UserSettingsDisabled = 'Enabled (user configuration disabled)'
        }
        Category = @{
            'Windows-Einstellungen' = 'Windows settings'; 'Sicherheitseinstellungen' = 'Security settings'
            'Administrative Vorlagen' = 'Administrative templates'; 'Registry-Werte' = 'Registry values'
            'Softwareinstallation' = 'Software installation'; 'Skripts' = 'Scripts'; 'Ordnerumleitung' = 'Folder redirection'; 'Einstellungen (Preferences)' = 'Preferences'
        }
        Action = @{ C = 'Create'; R = 'Replace'; U = 'Update'; D = 'Delete' }
        FindUnlinked = 'The GPO is not linked to any domain, OU or site.'
        FindAllLinksDisabled = 'All links of the GPO are disabled.'
        FindAllSettingsDisabled = 'The GPO is disabled completely.'
        FindReportFailed = 'The GPO report could not be read, the content is unknown.'
        FindSettingsNotShown = 'The GPO contains settings of an extension that the GPO report does not show (for example Citrix or another third-party extension). The settings are neither documented nor compared; the GPO is not treated as empty. Please check it with the tool of the vendor.'
        FindEmptyLinked = 'The GPO is linked but contains no configured settings (it has no effect).'
        FindEmpty = 'The GPO contains no configured settings.'
        FindVersionMismatch = 'The AD and SYSVOL versions differ (possible replication problem).'
        FindNoApplyPermission = 'No account has the right &quot;Apply group policy&quot;.'
        FindNoAuthUsersRead = 'Neither &quot;Authenticated Users&quot; nor &quot;Domain Computers&quot; can read the GPO; user policies are no longer applied since MS16-072.'
        FindNonAdminEdit = 'Non-administrative accounts{0} may edit the GPO: {1}'
        FindOwnDomainScope = ' of the own domain'
        FindForeignEdit = 'Accounts or groups of other domains may edit the GPO (delegated, for example from an admin domain; this can be intended, please review the delegation): {0}'
        FindUnknownTrustee = 'The ACL contains {0} SID(s) that cannot be resolved (deleted accounts or groups, trust not reachable): {1}'
        FindCpassword = 'A cpassword was found in SYSVOL (MS14-025, can be decrypted with a publicly known key): {0}'
        FindNoComment = 'No comment is maintained for the GPO (GPMC: tab &quot;Comment&quot;).'
        FindStale = 'The GPO has not been changed for {0} days (last {1}).'
        FindDanglingLink = 'Link to a GPO that does not exist or cannot be read by the account of this run ({0}): {1}'
        UnresolvableSid = '{0} (unresolvable)'
        ChangedByUnknownDc = 'not determinable (originating DC unknown)'; ChangedByUnknown = 'not determinable ({0})'
        BackToIndex = '&larr; Overview'; GpoDocTitle = 'GPO documentation: '
        NotMaintained = 'not maintained (GPOMetadata.csv: {0})'; NoCommentMaintained = '- (no comment maintained)'
        LblGpoName = 'GPO name'; LblGpoId = 'GPO ID'; LblComment = 'Comment (GPMC)'; LblStatus = 'Status'; LblCreated = 'Created on'
        LblCreatedBy = 'Created by / owner'; LblModified = 'Last modified on'; LblResponsible = 'Responsible'
        LblVersionAd = 'Version AD (computer/user)'; LblVersionSysvol = 'Version SYSVOL (computer/user)'
        H2General = 'General information'; H2Link = 'Link (scope)'
        ColType = 'Type'; ColLinkedTo = 'Linked to'; ColLinkOrder = 'Link order'; ColEnabled = 'Enabled'; ColEnforced = 'Enforced'
        ColStatus = 'Status'
        ColInheritanceBlocked = 'Inheritance blocked at target'; NotLinked = 'Not linked.'
        WmiNone = 'None'; NotReadable = 'not readable'; FilterNone = 'None'
        LblLinkedOus = 'Linked OU(s)'; LblLinkedDomain = 'Linked domain'; LblSecurityFiltering = 'Security filtering (apply)'
        LblWmiFilter = 'WMI filter'; LblEnforcement = 'Enforcement enabled'; LblInheritanceBlocked = 'Inheritance blocked (at one target)'
        H2Config = 'Configuration'; SearchSettings = 'Search the settings: '; SearchSettingsPlaceholder = 'Setting, value, comment ...'; JsHits = ' hits'
        BadgeEnabled = 'enabled'; BadgeDisabled = 'disabled'; ScopeComputer = 'Computer configuration'; ScopeUser = 'User configuration'; Policies = 'Policies'
        RegistryNote = 'Registry values from registry.pol (SYSVOL). To look them up, search for the key or value name at https://gpsearch.azurewebsites.net/ for example.'
        ColHive = 'Hive'; ColKey = 'Key'; ColValueName = 'Value name'; ColTypeAction = 'Type / action'; ColData = 'Data'
        ColSetting = 'Setting'; ColValue = 'Value'; ColComment = 'Comment'; NotConfigured = 'Not configured.'
        AllSettingsDetail = 'All settings in detail: '; NativeReport = 'Native GPO report (HTML)'
        NoReport = 'no report available'; ReportFailedPrefix = 'The GPO report could not be created: '
        H2Purpose = 'Purpose of the policy'; FromAdDescription = '(from the AD description)'; LblPurpose = 'Purpose / problem solved'; LblAffectedSystems = 'Affected systems'
        H2Impact = 'Impact'; LblAffectedLinkTargets = 'Affected link targets (active links)'; LblAffectedUserGroups = 'Affected user groups'
        LblAffectedComputers = 'Affected computers'; LblSideEffects = 'Possible side effects'; LblDependencies = 'Dependencies on other GPOs'
        H2Test = 'Test and approval'; LblTestEnv = 'Test environment'; LblTestDate = 'Test date'; LblTester = 'Tester'; LblApprovedBy = 'Approved by'
        H2Changes = 'Changes (change log)'; ColDate = 'Date'; ColChange = 'Change'; ColDetails = 'Details'; ColRecordedBy = 'Recorded by'
        ColChangedPerAd = 'Changed (per AD)'; NoChanges = 'No changes detected since the documentation began.'
        H2Rollback = 'Recovery / rollback'; LblBackup = 'Backup available'; LblBackupPath = 'Backup location'; LblBackupId = 'Backup ID'; LblNote = 'Note'
        RollbackDisable = 'Disable the GPO completely'; RollbackRemoveLink = 'Remove the link'; RollbackRestore = 'Restore from backup'
        RollbackSteps = 'Steps to disable / restore:'
        CreatedOn = 'Created on '; CreatedByUser = 'Created by '; H2Scope = 'Scope of this documentation'
        CardGpos = 'GPOs'; CardUnlinked = 'not linked'; CardDisabled = 'disabled'; CardFindings = 'with findings'; CardTargets = 'link targets with links'
        NativeAll = 'Native overall report (all GPOs)'; FilterLabel = 'Filter: '; FilterPlaceholder = 'GPO, code, text ...'
        H2Inventory = 'GPO inventory'; ColGpo = 'GPO'; ColLinks = 'Links'; ColOwner = 'Owner'; ColModifiedShort = 'Modified'; ColFindings = 'Findings'
        H2Findings = 'Findings'; ColCode = 'Code'; ColFinding = 'Finding'
        H2Conflicts = 'Setting conflicts ({0})'
        ConflictsNote = 'The same setting is configured with different values in several effective GPOs of the same link target (domain, OU or site). The GPO with the lowest precedence number wins. Security filtering and WMI filters are not taken into account; scripts, software installation and preferences are not checked.'
        H3ConflictPairs = 'Which GPOs conflict?'; ColPair = 'GPO pair'; ColConflicts = 'Conflicts'; H3PairDetails = 'Details per GPO pair'
        ScopeComputerShort = 'Computer'; ScopeUserShort = 'User'
        ColWins = 'Wins'; ColOverridden = 'Overridden'; ColLinkTargets = 'Link targets'; MoreConflicts = 'More conflicts: see Conflicts.csv.'
        H2Delegations = 'Delegated edit permissions ({0})'
        DelegationsNote = 'Accounts and groups that may edit GPOs besides the standard administrators. Identities of another domain (for example an admin domain) are often intended. It stands out when the same identity may edit many GPOs (at least 3 and at least half of all GPOs).'
        OriginOther = 'other domain'; OriginOwn = 'own domain'; XofY = '{0} of {1}'
        ColIdentity = 'Identity'; ColOrigin = 'Origin'; ColGpoNames = 'GPO names'
        H2Links = 'Links and order per domain, OU and site'
        LinksNote = 'GPOs can only be linked to the domain, to OUs and to sites (not to other AD containers such as CN=Users). Link order 1 = highest precedence within the link target. The effective order takes Enforced and Block Inheritance into account. Security filtering and WMI filters are shown per GPO but not factored in: whether a filtered GPO applies to a particular system or user is shown by Get-GPOEffectivePolicy. Site links are missing.'
        BadgeFiltered = 'filtered'; BadgeInheritanceBlocked = 'Inheritance blocked'; BadgeReadError = 'Read error'; LinksSuffix = ' links'
        H3DirectLinks = 'Direct links'; NoDirectLinks = 'No direct links.'; H3EffectiveOrder = 'Effective order (1 = wins)'
        ColPrecedence = 'Precedence'; ColLinkedAt = 'Linked at'; ColFilter = 'Filter'; NoEffective = 'No effective GPOs.'
        RunCompareTitle = 'Comparison of two GPO documentations'; LblDomain = 'Domain'; LblReference = 'Reference (older state)'; LblComparison = 'Comparison (newer state)'
        CardGpoChanges = 'GPO changes'; CardLinks = 'Links'; CardTargetsInheritance = 'Link targets / inheritance'; CardSettings = 'Settings'
        NoChangesBetween = 'No changes between the two states.'
        BadgeNew = 'New'; BadgeRemoved = 'Removed'; BadgeChanged = 'Changed'
        ColItem = 'Item'; ColBefore = 'Before'; ColAfter = 'After'; H2Gpos = 'GPOs'; ColLinkedWith = 'Linked to'
        H2LinkTargets = 'Link targets and inheritance'; ColLinkTarget = 'Link target'; ColArea = 'Area'
        CmpSecurityFiltering = 'Security filtering'; CmpSettingsCount = '{0}, {1} settings'; CmpLinkText = 'Order {0}, enforced {1}, enabled {2}'
        CompareTitle = 'GPO comparison'; CompareTitleDomain = 'GPO comparison in {0}'; CompareTitleFiles = 'GPO comparison (files)'; CompareTitleServers = 'GPO comparison of servers in {0}'
        CmpOnlyRef = 'Only in reference'; CmpOnlyDiff = 'Only in comparison'; CmpDifferent = 'Different'; CmpEqual = 'Equal'
        LblRef = 'Reference'; LblCmp = 'Comparison'; LblCreatedShort = 'Created'
        CardOnlyRef = 'only in reference'; CardOnlyDiff = 'only in comparison'; CardDifferent = 'different'; CardEqual = 'equal'; NoDifferences = 'No differences found.'
        RunInfoDomain = 'Documented domain'; RunInfoForest = 'Forest'; RunInfoDc = 'Domain Controller'
        RunInfoSource = 'Domain determined from'; RunInfoRunAs = 'Run as'; RunInfoRunOn = 'Run on'
    }
}

#region Helpers

function Get-GPOText {
    <#
    .SYNOPSIS
        Returns the texts of the generated pages for the current report language (de or en).
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param()

    $script:GpoText[$script:ReportLanguage]
}

function ConvertTo-HtmlText {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(ValueFromPipeline)]
        [AllowNull()]
        [object]$InputObject
    )

    process {
        [System.Net.WebUtility]::HtmlEncode([string]$InputObject)
    }
}

function ConvertTo-SafeFileName {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [string]$Name,

        [Parameter(Mandatory)]
        [string]$Id
    )

    $clean = ($Name -replace '[^\w\.\-]+', '_').Trim('_')
    if ([string]::IsNullOrEmpty($clean)) { $clean = 'GPO' }
    if ($clean.Length -gt 80) { $clean = $clean.Substring(0, 80) }
    '{0}_{1}' -f $clean, $Id.Substring(0, 8)
}

function Get-ParentDistinguishedName {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [string]$DistinguishedName
    )

    $separator = [regex]::Match($DistinguishedName, '(?<!\\),')
    if ($separator.Success) {
        $DistinguishedName.Substring($separator.Index + 1)
    }
}

# Client-side extension GUIDs that every administrative-template GPO carries (registry extension and its tool extensions).
# A GPO with any other extension GUID and no setting in its report holds content that the report cannot show.
$script:StandardExtensionGuid = @(
    '{35378EAC-683F-11D2-A89A-00C04FBBCFA2}', '{0F6B957D-509E-11D1-A7CC-0000F87571E3}', '{0F6B957E-509E-11D1-A7CC-0000F87571E3}'
    '{D02B1F72-3407-48AE-BA88-E8213C6761F1}', '{D02B1F73-3407-48AE-BA88-E8213C6761F1}', '{00000000-0000-0000-0000-000000000000}'
)

function Get-ContainerSortKey {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [string]$DistinguishedName
    )

    $parts = [regex]::Split($DistinguishedName, '(?<!\\),')
    [array]::Reverse($parts)
    ($parts -join ',').ToLowerInvariant()
}

function Get-ContainerDepth {
    [CmdletBinding()]
    [OutputType([int])]
    param(
        [Parameter(Mandatory)]
        [string]$DistinguishedName
    )

    $parts = [regex]::Split($DistinguishedName, '(?<!\\),')
    @($parts | Where-Object { $_ -notmatch '^DC=' }).Count
}

function ConvertTo-HtmlTable {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [string[]]$Header,

        [AllowEmptyCollection()]
        [object[]]$Row = @(),

        [string]$EmptyText = (Get-GPOText).NoEntries,

        # CSS class of the table and optional column widths (for example '22%') for a fixed, narrow layout.
        [string]$Class,
        [string[]]$ColumnWidth = @()
    )

    if ($Row.Count -eq 0) {
        return '<p class="muted">{0}</p>' -f $EmptyText
    }

    $sb = [System.Text.StringBuilder]::new()
    [void]$sb.Append($(if ($Class) { "<table class=""$Class"">" } else { '<table>' }))
    if ($ColumnWidth.Count -gt 0) {
        [void]$sb.Append('<colgroup>')
        foreach ($width in $ColumnWidth) { [void]$sb.Append("<col style=""width:$width"">") }
        [void]$sb.Append('</colgroup>')
    }
    [void]$sb.Append('<tr>')
    foreach ($h in $Header) { [void]$sb.Append("<th>$h</th>") }
    [void]$sb.AppendLine('</tr>')
    foreach ($r in $Row) {
        [void]$sb.Append('<tr>')
        foreach ($cell in $r) { [void]$sb.Append("<td>$cell</td>") }
        [void]$sb.AppendLine('</tr>')
    }
    [void]$sb.AppendLine('</table>')
    $sb.ToString()
}

function ConvertTo-HtmlKeyValueTable {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [System.Collections.Specialized.OrderedDictionary]$Data
    )

    $sb = [System.Text.StringBuilder]::new()
    [void]$sb.AppendLine('<table>')
    foreach ($key in $Data.Keys) {
        [void]$sb.AppendLine("<tr><td class=""k"">$key</td><td>$($Data[$key])</td></tr>")
    }
    [void]$sb.AppendLine('</table>')
    $sb.ToString()
}

function ConvertTo-HtmlPage {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [string]$Title,

        [Parameter(Mandatory)]
        [string]$Body
    )

    @"
<!DOCTYPE html>
<html lang="$((Get-GPOText).HtmlLang)"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>$(ConvertTo-HtmlText $Title)</title>
<style>
$script:GpoDocCss
</style></head><body>
<main class="wrap">
$Body
</main>
</body></html>
"@
}

function Write-Utf8File {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Path,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Content,

        [switch]$Bom
    )

    $encoding = [System.Text.UTF8Encoding]::new([bool]$Bom)
    [System.IO.File]::WriteAllText($Path, $Content, $encoding)
}

function Write-CsvFile {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Path,

        [AllowEmptyCollection()]
        [object[]]$InputObject = @()
    )

    # Semicolon + UTF-8 BOM so German Excel opens the file correctly.
    $lines = @(ConvertTo-CsvLine -InputObject $InputObject)
    [System.IO.File]::WriteAllLines($Path, $lines, [System.Text.UTF8Encoding]::new($true))
}

function ConvertTo-CsvLine {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [AllowEmptyCollection()]
        [object[]]$InputObject = @()
    )

    # Windows PowerShell 5.1 needs -NoTypeInformation; PowerShell 7 treats it as obsolete.
    $parameters = @{ Delimiter = ';' }
    if ($PSVersionTable.PSVersion.Major -lt 6) { $parameters.NoTypeInformation = $true }
    @($InputObject | ConvertTo-Csv @parameters)
}

function Test-DnsHostName {
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [AllowNull()][AllowEmptyString()]
        [string]$Value
    )

    # DNS or NetBIOS name: no DN (CN=...), URL (ldap://), backslash, inner blanks or wildcards. Outer blanks are trimmed later.
    $Value.Trim() -match '^(?=.{1,253}\.?$)[A-Za-z0-9_]([A-Za-z0-9_-]{0,61}[A-Za-z0-9_])?(\.[A-Za-z0-9_]([A-Za-z0-9_-]{0,61}[A-Za-z0-9_])?)*\.?$'
}

function Test-ComputerName {
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [AllowNull()][AllowEmptyString()]
        [string]$Value
    )

    # Host name, FQDN, or domain\computer (the formats Get-GPResultantSetOfPolicy -Computer accepts).
    if ($Value.Trim() -match '^([^\\]+)\\([^\\]+)$') {
        (Test-DnsHostName $Matches[1]) -and (Test-DnsHostName $Matches[2])
    } else {
        Test-DnsHostName $Value
    }
}

function Assert-DnsHostName {
    [CmdletBinding()]
    param([string]$Value, [string]$ParameterName = 'value')

    # An empty value means "not specified" (callers pass optional values through unchanged).
    if ([string]::IsNullOrWhiteSpace($Value)) { return $true }
    if (-not (Test-DnsHostName $Value)) {
        throw "'$Value' is not a valid $ParameterName. Use a DNS or NetBIOS name such as corp.local or dc01.corp.local, not a DN, URL or DOMAIN\name."
    }
    $true
}

function Assert-ComputerName {
    [CmdletBinding()]
    param([string]$Value)

    if (-not (Test-ComputerName $Value)) {
        throw "'$Value' is not a valid computer name. Use a host name, an FQDN or domain\computer."
    }
    $true
}

function Assert-FolderPath {
    [CmdletBinding()]
    param([string]$Value)

    if ([string]::IsNullOrWhiteSpace($Value)) { throw 'The path must not be empty.' }
    if ($Value.IndexOfAny([System.IO.Path]::GetInvalidPathChars()) -ge 0) { throw "The path '$Value' contains invalid characters." }
    if (Test-Path -LiteralPath $Value -PathType Leaf) { throw "'$Value' is an existing file, a folder is required." }
    $true
}

function Assert-ExistingFolder {
    [CmdletBinding()]
    param([string]$Value)

    if (-not (Test-Path -LiteralPath $Value -PathType Container)) { throw "The folder '$Value' does not exist." }
    $true
}

function Assert-NewFilePath {
    [CmdletBinding()]
    param([string]$Value)

    if ([string]::IsNullOrWhiteSpace($Value)) { throw 'The file path must not be empty.' }
    if ($Value.IndexOfAny([System.IO.Path]::GetInvalidPathChars()) -ge 0) { throw "The path '$Value' contains invalid characters." }
    if (Test-Path -LiteralPath $Value -PathType Container) { throw "'$Value' is an existing folder, a file path such as '$Value\result.csv' is required." }
    $true
}

function Assert-ValidCredential {
    [CmdletBinding()]
    param([AllowNull()][pscredential]$Credential)

    if (-not $Credential) { return }
    $user = $Credential.UserName
    if ([string]::IsNullOrWhiteSpace($user)) { throw 'The credential has no user name.' }
    # A plain user name would be treated as a local account of the target, so require a domain part.
    if ($user -notmatch '^[^\\@\s]+\\[^\\@\s]+$' -and $user -notmatch '^[^\\@\s]+@[^\\@\s]+$') {
        throw "The user name '$user' needs a domain: use 'DOMAIN\user' or 'user@domain.tld'."
    }
    if ($Credential.Password.Length -eq 0) { throw "The credential for '$user' has an empty password." }
}

function Import-GPORequiredModule {
    # Imports the Windows modules and turns the raw import errors into a message that says what to install.
    [CmdletBinding()]
    param([Parameter(Mandatory)][string[]]$Name)

    foreach ($module in $Name) {
        try {
            # No Get-Module -ListAvailable check: PowerShell 7 does not list the Windows PowerShell only module GroupPolicy, Import-Module loads it through the compatibility session.
            Import-Module $module -ErrorAction Stop
        } catch {
            $text = '{0} {1}' -f $_.FullyQualifiedErrorId, $_.Exception.Message
            if ($text -match 'Microsoft\.GroupPolicy\.Management') {
                throw "The Group Policy Management feature (GPMC) is missing or incomplete on this computer: the module '$module' cannot load 'Microsoft.GroupPolicy.Management.Interop'. Install it (Windows Server and domain controllers: Install-WindowsFeature GPMC; Windows 10/11: Add-WindowsCapability -Online -Name 'Rsat.GroupPolicy.Management.Tools~~~~0.0.1.0'), then start a new PowerShell window."
            }
            if ($text -match 'ModuleNotFound|no valid module file was found') {
                throw "Module '$module' not found. Install the RSAT tools (Windows Server: Install-WindowsFeature GPMC, RSAT-AD-PowerShell; Windows 10/11: Add-WindowsCapability -Online -Name 'Rsat.GroupPolicy.Management.Tools~~~~0.0.1.0', 'Rsat.ActiveDirectory.DS-LDS.Tools~~~~0.0.1.0')."
            }
            throw
        }
    }
}

#endregion

#region Target domain and alternate credentials

# Account recorded in the change log; set for the duration of a documentation run.
$script:RecordedBy = $null

function Invoke-AsCredential {
    <#
    .SYNOPSIS
        Runs a script block with alternate NETWORK credentials (like "runas /netonly").
    .DESCRIPTION
        The GroupPolicy cmdlets have no -Credential parameter and always use the token of the current user.
        This function logs on with the given credential (LOGON32_LOGON_NEW_CREDENTIALS) and impersonates it
        on the current thread: local access (files, process) keeps using the current user, every outbound
        network connection (LDAP, RPC, SMB/SYSVOL, ADWS) authenticates as the given account. This is the
        way to document another forest from an admin forest account.
        The logon type does not validate the password; a wrong credential only fails on the first remote
        access. Resolve-GPOTarget validates it up front.
    .PARAMETER Credential
        Account in UPN (admin@adminforest.local) or DOMAIN\user form. Without a credential the script
        block simply runs as the current user.
    .PARAMETER ScriptBlock
        Code to run. Receives ArgumentList as arguments.
    .PARAMETER ArgumentList
        Arguments that are passed to the script block.
    .EXAMPLE
        Invoke-AsCredential -Credential $cred -ScriptBlock { Get-GPO -All -Domain customer.local }
    #>
    [CmdletBinding()]
    param(
        [pscredential]$Credential,

        [Parameter(Mandatory)]
        [scriptblock]$ScriptBlock,

        [object[]]$ArgumentList = @()
    )

    if (-not $Credential) {
        & $ScriptBlock @ArgumentList
        return
    }
    Assert-ValidCredential -Credential $Credential

    if (-not ('GPODocumentation.Native.Logon' -as [type])) {
        Add-Type -Namespace 'GPODocumentation.Native' -Name 'Logon' -MemberDefinition @'
[System.Runtime.InteropServices.DllImport("advapi32.dll", SetLastError = true, CharSet = System.Runtime.InteropServices.CharSet.Unicode)]
public static extern bool LogonUser(string user, string domain, System.IntPtr password, int logonType, int provider, out System.IntPtr token);
[System.Runtime.InteropServices.DllImport("advapi32.dll", SetLastError = true)]
public static extern bool ImpersonateLoggedOnUser(System.IntPtr token);
[System.Runtime.InteropServices.DllImport("advapi32.dll", SetLastError = true)]
public static extern bool RevertToSelf();
[System.Runtime.InteropServices.DllImport("kernel32.dll", SetLastError = true)]
public static extern bool CloseHandle(System.IntPtr handle);
'@
    }

    $network = $Credential.GetNetworkCredential()
    $domain = if ($network.Domain) { $network.Domain } else { $null }
    $passwordPtr = [System.Runtime.InteropServices.Marshal]::SecureStringToGlobalAllocUnicode($Credential.Password)
    $token = [System.IntPtr]::Zero
    try {
        # 9 = LOGON32_LOGON_NEW_CREDENTIALS, 3 = LOGON32_PROVIDER_WINNT50
        if (-not [GPODocumentation.Native.Logon]::LogonUser($network.UserName, $domain, $passwordPtr, 9, 3, [ref]$token)) {
            $code = [System.Runtime.InteropServices.Marshal]::GetLastWin32Error()
            throw [System.ComponentModel.Win32Exception]::new($code)
        }
    } finally {
        [System.Runtime.InteropServices.Marshal]::ZeroFreeGlobalAllocUnicode($passwordPtr)
    }

    try {
        if (-not [GPODocumentation.Native.Logon]::ImpersonateLoggedOnUser($token)) {
            $code = [System.Runtime.InteropServices.Marshal]::GetLastWin32Error()
            throw [System.ComponentModel.Win32Exception]::new($code)
        }
        try {
            & $ScriptBlock @ArgumentList
        } finally {
            $null = [GPODocumentation.Native.Logon]::RevertToSelf()
        }
    } finally {
        $null = [GPODocumentation.Native.Logon]::CloseHandle($token)
    }
}

function Test-GPOAdwsPort {
    # True when the host answers on the Active Directory Web Services port (TCP 9389) within the timeout.
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][string]$HostName, [int]$TimeoutMs = 2500)

    $client = [System.Net.Sockets.TcpClient]::new()
    try {
        $async = $client.BeginConnect($HostName, 9389, $null, $null)
        if (-not $async.AsyncWaitHandle.WaitOne($TimeoutMs)) { return $false }
        $client.EndConnect($async)
        $true
    } catch {
        $false
    } finally {
        $client.Close()
    }
}

function Get-GPODomainControllerCandidate {
    <#
    .SYNOPSIS
        Lists domain controllers of a domain to try when the one that the locator picked cannot be reached.
    .DESCRIPTION
        Asks the DC locator again without the ADWS preference and with a forced rediscovery, then reads the DNS SRV records
        (_ldap._tcp.dc._msdcs.<domain>) for all domain controllers. Names that were already tried are left out.
    .PARAMETER Domain
        DNS name of the domain.
    .PARAMETER Exclude
        Host names that were already tried.
    .OUTPUTS
        System.String
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Domain, [string[]]$Exclude = @())

    $seen = @{}
    foreach ($name in $Exclude) { if ($name) { $seen[$name.ToLowerInvariant()] = $true } }
    $found = [System.Collections.Generic.List[string]]::new()
    try { $found.Add([string](Get-ADDomainController -Discover -ForceDiscover -DomainName $Domain -ErrorAction Stop).HostName) } catch { Write-Verbose "DC locator (forced): $($_.Exception.Message)" }
    try {
        foreach ($record in (Resolve-DnsName -Name ('_ldap._tcp.dc._msdcs.{0}' -f $Domain) -Type SRV -ErrorAction Stop)) {
            if ($record.PSObject.Properties['NameTarget'] -and $record.NameTarget) { $found.Add([string]$record.NameTarget) }
        }
    } catch { Write-Verbose "DNS SRV lookup: $($_.Exception.Message)" }
    foreach ($name in $found) {
        $clean = $name.Trim().TrimEnd('.')
        if ($clean -and -not $seen.ContainsKey($clean.ToLowerInvariant())) { $seen[$clean.ToLowerInvariant()] = $true; $clean }
    }
}

function Resolve-GPOTarget {
    <#
    .SYNOPSIS
        Determines the domain, domain controller and forest to document and validates access.
    .DESCRIPTION
        Without -Domain the domain of THIS COMPUTER is used (the member server the tool runs on), never the
        domain of the logged-on account. This matters when an admin from a separate admin forest runs the
        tool on a customer member server.
        With -Server only, the domain is derived from that domain controller.
        The function always talks to the domain with -Credential (if given), so wrong credentials or an
        unreachable domain fail here with a clear message instead of in the middle of a run.
    .PARAMETER Domain
        DNS name of the target domain. Default: the domain of the local computer.
    .PARAMETER Server
        Domain controller to use. Default: one is located via DNS (ADWS preferred) and then used for all calls.
    .PARAMETER Credential
        Account for the target domain (UPN or DOMAIN\user), e.g. an admin from another forest.
    .OUTPUTS
        PSCustomObject with Domain, NetBiosName, Forest, Server, DomainSid and Source.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [ValidateScript({ Assert-DnsHostName $_ 'domain name' })]
        [string]$Domain,

        [ValidateScript({ Assert-DnsHostName $_ 'server name' })]
        [string]$Server,

        [pscredential]$Credential
    )

    Assert-ValidCredential -Credential $Credential
    $Domain = $Domain.Trim().TrimEnd('.')
    $Server = $Server.Trim().TrimEnd('.')
    $source = if ($Domain) { 'Parameter' } else { 'Derived from -Server' }
    if (-not $Domain -and -not $Server) {
        $computer = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop
        if (-not $computer.PartOfDomain) {
            throw ('This computer ({0}) is not domain joined. Specify -Domain and/or -Server.' -f $computer.Name)
        }
        $Domain = $computer.Domain
        $source = 'Local computer domain'
    }

    $adParams = @{}
    if ($Credential) { $adParams.Credential = $Credential }

    $serverGiven = [bool]$Server
    if (-not $Server) {
        try {
            $locator = @{ Discover = $true; DomainName = $Domain; Service = 'ADWS'; ErrorAction = 'Stop' }
            $Server = (Get-ADDomainController @locator).HostName | Select-Object -First 1
        } catch {
            Write-Warning "No domain controller located for '$Domain' ($($_.Exception.Message)); using the domain name."
            $Server = $Domain
        }
    }

    $who = if ($Credential) { $Credential.UserName } else { '{0}\{1}' -f $env:USERDOMAIN, $env:USERNAME }
    try {
        $domainObject = Get-ADDomain -Server $Server @adParams -ErrorAction Stop
    } catch {
        $firstError = $_.Exception.Message
        # Wrong credentials are not a reachability problem: another domain controller would refuse them as well.
        $credentialProblem = $firstError -match 'password|credential|logon failure|access is denied|unauthorized|not permitted'
        $domainObject = $null
        $tried = [System.Collections.Generic.List[string]]::new()
        $tried.Add(('{0} ({1})' -f $Server, ($firstError -replace '\s+', ' ').Trim()))
        if (-not $serverGiven -and -not $credentialProblem) {
            $triedName = @($Server)
            foreach ($candidate in @(Get-GPODomainControllerCandidate -Domain $Domain -Exclude $triedName | Select-Object -First 6)) {
                if (-not (Test-GPOAdwsPort -HostName $candidate)) { $tried.Add(('{0} (no answer on TCP 9389)' -f $candidate)); continue }
                try {
                    $domainObject = Get-ADDomain -Server $candidate @adParams -ErrorAction Stop
                    Write-Warning "Domain controller '$Server' of '$Domain' cannot be reached; using '$candidate' instead."
                    $Server = $candidate
                    break
                } catch {
                    $tried.Add(('{0} ({1})' -f $candidate, ($_.Exception.Message -replace '\s+', ' ').Trim()))
                }
            }
        }
        if (-not $domainObject) {
            $advice = if ($credentialProblem) { 'Check the account and password.' } else {
                'Check the DNS name, the network path and the firewall (TCP 9389 for Active Directory Web Services), and that the service "Active Directory Web Services" runs on a domain controller of the domain. ' +
                'You can also name a reachable domain controller with -Server.'
            }
            throw "Cannot query domain '$Domain' as '$who'. Tried: $($tried -join '; '). $advice"
        }
    }

    if ($Domain -and $domainObject.DNSRoot -ne $Domain -and $domainObject.NetBIOSName -ne $Domain) {
        $hint = if ($Domain -eq $Server -or $Domain -eq $domainObject.DNSRoot) { '' } else {
            " If '$Domain' is the name of a domain controller, pass it with -Server and omit -Domain."
        }
        throw "Server '$Server' belongs to '$($domainObject.DNSRoot)', not to '$Domain'.$hint"
    }

    [pscustomobject]@{
        Domain      = $domainObject.DNSRoot
        NetBiosName = $domainObject.NetBIOSName
        Forest      = $domainObject.Forest
        Server      = $Server
        DomainSid   = $domainObject.DomainSID.Value
        Source      = $source
    }
}

#endregion

#region Data collection

function Get-GPOInventory {
    <#
    .SYNOPSIS
        Returns one inventory object per GPO (general data, WMI filter, security filtering).
    .PARAMETER Domain
        DNS name of the domain. Defaults to the domain of the current user.
    .PARAMETER Server
        Optional domain controller to query.
    .OUTPUTS
        System.Management.Automation.PSCustomObject
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [string]$Domain,
        [string]$Server
    )

    $common = @{}
    if ($Domain) { $common.Domain = $Domain }
    if ($Server) { $common.Server = $Server }

    $gpos = @(Get-GPO -All @common -ErrorAction Stop)

    # Extensions (client-side extension GUIDs) registered on each GPO, read with one query. A GPO whose report shows no
    # settings but has extensions of a third party (for example Citrix) must not be reported as empty.
    $extensionById = @{}
    try {
        $adc = @{}
        if ($Server) { $adc.Server = $Server } elseif ($Domain) { $adc.Server = $Domain }
        $policiesBase = 'CN=Policies,CN=System,{0}' -f (Get-ADDomain @adc -ErrorAction Stop).DistinguishedName
        foreach ($policy in @(Get-ADObject -SearchBase $policiesBase -SearchScope OneLevel -LDAPFilter '(objectClass=groupPolicyContainer)' `
                    -Properties gPCMachineExtensionNames, gPCUserExtensionNames @adc -ErrorAction Stop)) {
            $text = '{0} {1}' -f $policy.gPCMachineExtensionNames, $policy.gPCUserExtensionNames
            $guids = @([regex]::Matches($text, '\{[0-9A-Fa-f-]{36}\}') | ForEach-Object { $_.Value.ToUpperInvariant() } |
                    Where-Object { $_ -notin $script:StandardExtensionGuid } | Select-Object -Unique)
            $extensionById[$policy.Name.Trim('{', '}').ToLowerInvariant()] = $guids
        }
    } catch {
        Write-Verbose "Extensions of the GPOs could not be read: $($_.Exception.Message)"
    }
    $index = 0
    foreach ($gpo in $gpos) {
        $index++
        Write-Progress -Activity 'Reading GPO inventory' -Status $gpo.DisplayName `
            -PercentComplete (100 * $index / [math]::Max($gpos.Count, 1))

        $securityFiltering = $null
        $permissions = $null
        try {
            # Get-GPPermission names its domain parameter -DomainName (unlike the other GroupPolicy cmdlets).
            $permissionParams = @{}
            if ($Domain) { $permissionParams.DomainName = $Domain }
            if ($Server) { $permissionParams.Server = $Server }
            $permissions = @(
                foreach ($entry in (Get-GPPermission -Guid $gpo.Id -All @permissionParams -ErrorAction Stop)) {
                    $sid = $null
                    if ($entry.Trustee.PSObject.Properties['Sid'] -and $entry.Trustee.Sid) { $sid = $entry.Trustee.Sid.ToString() }
                    $trusteeDomain = if ($entry.Trustee.PSObject.Properties['Domain'] -and $entry.Trustee.Domain) { [string]$entry.Trustee.Domain } else { $null }
                    $trusteeName = [string]$entry.Trustee.Name
                    # An unresolved trustee (deleted account, trust not reachable) has no name: use the SID string.
                    if ([string]::IsNullOrWhiteSpace($trusteeName) -and $sid) { $trusteeName = $sid }
                    [pscustomobject]@{
                        Name        = $trusteeName
                        Domain      = $trusteeDomain
                        Sid         = $sid
                        TrusteeType = [string]$entry.Trustee.SidType
                        Permission  = [string]$entry.Permission
                        Denied      = [bool]$entry.Denied
                        Inherited   = [bool]$entry.Inherited
                    }
                }
            )
            $securityFiltering = @($permissions | Where-Object { $_.Permission -eq 'GpoApply' -and -not $_.Denied } | ForEach-Object { $_.Name })
        } catch {
            Write-Warning "Security filtering of '$($gpo.DisplayName)' could not be read: $($_.Exception.Message)"
        }

        [pscustomobject]@{
            Id                  = $gpo.Id.ToString()
            DisplayName         = $gpo.DisplayName
            Description         = $gpo.Description
            Status              = [string]$gpo.GpoStatus
            CreationTime        = $gpo.CreationTime
            ModificationTime    = $gpo.ModificationTime
            Owner               = $gpo.Owner
            WmiFilterName       = if ($gpo.WmiFilter) { $gpo.WmiFilter.Name } else { $null }
            WmiFilterDescription = if ($gpo.WmiFilter) { $gpo.WmiFilter.Description } else { $null }
            WmiFilterId         = if ($gpo.WmiFilter -and ([string]$gpo.WmiFilter.Path) -match '\{([0-9A-Fa-f-]{36})\}') { $Matches[1].ToLowerInvariant() } else { $null }
            ComputerVersionAD   = $gpo.Computer.DSVersion
            ComputerVersionSysvol = $gpo.Computer.SysvolVersion
            UserVersionAD       = $gpo.User.DSVersion
            UserVersionSysvol   = $gpo.User.SysvolVersion
            SecurityFiltering   = $securityFiltering
            Permissions         = $permissions
            ExtensionGuid       = @(if ($extensionById.ContainsKey($gpo.Id.ToString().ToLowerInvariant())) { $extensionById[$gpo.Id.ToString().ToLowerInvariant()] })
        }
    }
    Write-Progress -Activity 'Reading GPO inventory' -Completed
}

function Get-GPOContainerInventory {
    <#
    .SYNOPSIS
        Returns the domain root and every OU with its ordered GPO links and the Block-Inheritance flag.
    .DESCRIPTION
        Uses Get-GPInheritance per link target. GPOs can only be linked to the domain, to OUs and to sites, not to
        other AD containers such as CN=Users, so only these are read (sites by Get-GPOSiteContainerInventory).
        A target that cannot be read is returned with
        ReadError set instead of being silently treated as "no links".
    .OUTPUTS
        System.Management.Automation.PSCustomObject
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [string]$Domain,
        [string]$Server,
        [pscredential]$Credential
    )

    $adParams = @{}
    if ($Server) { $adParams.Server = $Server } elseif ($Domain) { $adParams.Server = $Domain }
    if ($Credential) { $adParams.Credential = $Credential }
    $gpParams = @{}
    if ($Domain) { $gpParams.Domain = $Domain }
    if ($Server) { $gpParams.Server = $Server }

    $domainObject = Get-ADDomain @adParams -ErrorAction Stop
    $targets = [System.Collections.Generic.List[object]]::new()
    $targets.Add([pscustomobject]@{
            Scope             = 'Domain'
            Name              = $domainObject.DNSRoot
            DistinguishedName = $domainObject.DistinguishedName
        })
    foreach ($ou in (Get-ADOrganizationalUnit -Filter * @adParams -ErrorAction Stop)) {
        $targets.Add([pscustomobject]@{
                Scope             = 'OU'
                Name              = $ou.Name
                DistinguishedName = $ou.DistinguishedName
            })
    }

    $sorted = @($targets | Sort-Object { Get-ContainerSortKey $_.DistinguishedName })
    $index = 0
    foreach ($target in $sorted) {
        $index++
        Write-Progress -Activity 'Reading GPO links' -Status $target.DistinguishedName `
            -PercentComplete (100 * $index / $sorted.Count)

        $links = @()
        $blocked = $false
        $readError = $null
        try {
            $inheritance = Get-GPInheritance -Target $target.DistinguishedName @gpParams -ErrorAction Stop
            $blocked = [bool]$inheritance.GpoInheritanceBlocked
            $links = @(
                foreach ($link in $inheritance.GpoLinks) {
                    [pscustomobject]@{
                        Order    = [int]$link.Order
                        GpoId    = $link.GpoId.ToString()
                        GpoName  = $link.DisplayName
                        Enabled  = [bool]$link.Enabled
                        Enforced = [bool]$link.Enforced
                    }
                }
            ) | Sort-Object Order
        } catch {
            $readError = $_.Exception.Message
            Write-Warning "Links of '$($target.DistinguishedName)' could not be read: $readError"
        }

        [pscustomobject]@{
            Scope                    = $target.Scope
            Name                     = $target.Name
            DistinguishedName        = $target.DistinguishedName
            ParentDistinguishedName  = Get-ParentDistinguishedName $target.DistinguishedName
            BlockInheritance         = $blocked
            Links                    = @($links)
            ReadError                = $readError
        }
    }
    Write-Progress -Activity 'Reading GPO links' -Completed
}

function ConvertFrom-GPLink {
    <#
    .SYNOPSIS
        Parses a gPLink attribute value into link objects with Link Order.
    .DESCRIPTION
        gPLink lists the links lowest priority first, so the last entry has Link Order 1.
        Option bit 1 = link disabled, bit 2 = enforced.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [AllowNull()]
        [AllowEmptyString()]
        [string]$GPLink
    )

    if ([string]::IsNullOrWhiteSpace($GPLink)) { return }
    $linkMatches = [regex]::Matches($GPLink, '\[LDAP://(?<dn>[^;\]]+);(?<opt>\d+)\]', 'IgnoreCase')
    $count = $linkMatches.Count
    for ($i = 0; $i -lt $count; $i++) {
        $entry = $linkMatches[$i]
        $guid = [regex]::Match($entry.Groups['dn'].Value, '\{[0-9a-fA-F-]{36}\}').Value.Trim('{', '}')
        $options = [int]$entry.Groups['opt'].Value
        [pscustomobject]@{
            GpoId    = $guid.ToLowerInvariant()
            Order    = $count - $i
            Enabled  = -not [bool]($options -band 1)
            Enforced = [bool]($options -band 2)
        }
    }
}

function Get-GPOSiteContainerInventory {
    <#
    .SYNOPSIS
        Returns AD sites with their GPO links (Get-GPInheritance does not support sites).
    .PARAMETER GpoNameById
        Hashtable GpoId (lowercase, no braces) -> display name.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$GpoNameById,

        [string]$Domain,
        [string]$Server,
        [pscredential]$Credential
    )

    $adParams = @{}
    if ($Server) { $adParams.Server = $Server } elseif ($Domain) { $adParams.Server = $Domain }
    if ($Credential) { $adParams.Credential = $Credential }

    $configurationNc = (Get-ADRootDSE @adParams -ErrorAction Stop).configurationNamingContext
    $sites = Get-ADObject -SearchBase "CN=Sites,$configurationNc" -LDAPFilter '(objectClass=site)' `
        -Properties gPLink @adParams -ErrorAction Stop

    foreach ($site in ($sites | Sort-Object Name)) {
        $links = @(
            ConvertFrom-GPLink -GPLink $site.gPLink | ForEach-Object {
                $name = $GpoNameById[$_.GpoId]
                if (-not $name) { $name = '(unknown GPO {0})' -f $_.GpoId }
                [pscustomobject]@{
                    Order    = $_.Order
                    GpoId    = $_.GpoId
                    GpoName  = $name
                    Enabled  = $_.Enabled
                    Enforced = $_.Enforced
                }
            } | Sort-Object Order
        )

        [pscustomobject]@{
            Scope                   = 'Site'
            Name                    = $site.Name
            DistinguishedName       = $site.DistinguishedName
            ParentDistinguishedName = $null
            BlockInheritance        = $false
            Links                   = $links
            ReadError               = $null
        }
    }
}

function ConvertFrom-GPOReportXml {
    <#
    .SYNOPSIS
        Extracts the documentation relevant facts from a Get-GPOReport XML string.
    .OUTPUTS
        PSCustomObject with Hash (stable across runs), enabled flags, configured extensions and links.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string]$XmlText
    )

    $doc = [xml]$XmlText
    $root = '/*[local-name()="GPO"]'

    $getText = {
        param([string]$XPath)
        $node = $doc.SelectSingleNode($XPath)
        if ($node) { $node.InnerText }
    }
    $getList = {
        param([string]$XPath)
        @($doc.SelectNodes($XPath) | ForEach-Object { $_.InnerText })
    }

    $computerExt = @(& $getList "$root/*[local-name()='Computer']/*[local-name()='ExtensionData']/*[local-name()='Name']")
    $userExt = @(& $getList "$root/*[local-name()='User']/*[local-name()='ExtensionData']/*[local-name()='Name']")

    $links = @(
        foreach ($node in $doc.SelectNodes("$root/*[local-name()='LinksTo']")) {
            [pscustomobject]@{
                Name     = $node.SelectSingleNode("*[local-name()='SOMName']").InnerText
                Path     = $node.SelectSingleNode("*[local-name()='SOMPath']").InnerText
                Enabled  = $node.SelectSingleNode("*[local-name()='Enabled']").InnerText -eq 'true'
                Enforced = $node.SelectSingleNode("*[local-name()='NoOverride']").InnerText -eq 'true'
            }
        }
    )

    # Volatile parts (read time, link list) must not change the hash, otherwise every run looks like an edit.
    $stable = $XmlText -replace '(?s)<ReadTime>.*?</ReadTime>', '' -replace '(?s)<LinksTo>.*?</LinksTo>', ''
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $hash = [System.BitConverter]::ToString(
            $sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($stable))) -replace '-'
    } finally {
        $sha.Dispose()
    }

    [pscustomobject]@{
        Hash               = $hash
        ComputerEnabled    = (& $getText "$root/*[local-name()='Computer']/*[local-name()='Enabled']") -eq 'true'
        UserEnabled        = (& $getText "$root/*[local-name()='User']/*[local-name()='Enabled']") -eq 'true'
        ComputerExtensions = $computerExt
        UserExtensions     = $userExt
        IsEmpty            = ($computerExt.Count + $userExt.Count) -eq 0
        Links              = $links
    }
}

function Export-GPOReportSet {
    <#
    .SYNOPSIS
        Writes the native HTML and XML report of every GPO and returns the parsed facts per GPO.
    .PARAMETER Inventory
        Output of Get-GPOInventory.
    .PARAMETER ReportPath
        Folder that receives <name>.html and <name>.xml.
    .PARAMETER SkipHtml
        Write only the XML report (the settings are read from it); the native HTML report per GPO is skipped.
    .OUTPUTS
        System.Management.Automation.PSCustomObject
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [object[]]$Inventory,

        [Parameter(Mandatory)]
        [string]$ReportPath,

        [string]$Domain,
        [string]$Server,
        [switch]$SkipHtml
    )

    $common = @{}
    if ($Domain) { $common.Domain = $Domain }
    if ($Server) { $common.Server = $Server }
    $null = New-Item -ItemType Directory -Path $ReportPath -Force

    $progressActivity = if ($SkipHtml) { 'Exporting GPO report XML (HTML skipped, the settings are read from the XML)' } else { 'Exporting GPO reports' }
    $index = 0
    try {
        foreach ($gpo in $Inventory) {
            $index++
            Write-Progress -Activity $progressActivity -Status $gpo.DisplayName `
                -PercentComplete (100 * $index / [math]::Max($Inventory.Count, 1))

            $baseName = ConvertTo-SafeFileName -Name $gpo.DisplayName -Id $gpo.Id
            $htmlFile = Join-Path $ReportPath "$baseName.html"
            $xmlFile = Join-Path $ReportPath "$baseName.xml"

            try {
                $xmlText = Get-GPOReport -Guid $gpo.Id -ReportType Xml @common -ErrorAction Stop
                # The XML declares UTF-16, so the file is written as UTF-16 to stay loadable.
                [System.IO.File]::WriteAllText($xmlFile, $xmlText, [System.Text.Encoding]::Unicode)
                if (-not $SkipHtml) { Get-GPOReport -Guid $gpo.Id -ReportType Html -Path $htmlFile @common -ErrorAction Stop }

                $parsed = ConvertFrom-GPOReportXml -XmlText $xmlText
                [pscustomobject]@{
                    GpoId              = $gpo.Id
                    BaseName           = $baseName
                    HtmlFile           = $(if ($SkipHtml) { $null } else { "$baseName.html" })
                    XmlFile            = "$baseName.xml"
                    Hash               = $parsed.Hash
                    ComputerEnabled    = $parsed.ComputerEnabled
                    UserEnabled        = $parsed.UserEnabled
                    ComputerExtensions = $parsed.ComputerExtensions
                    UserExtensions     = $parsed.UserExtensions
                    IsEmpty            = $parsed.IsEmpty
                    Links              = $parsed.Links
                    Settings           = @(Get-GPOSettingRow -XmlText $xmlText)
                    Error              = $null
                }
            } catch {
                Write-Warning "Report of '$($gpo.DisplayName)' failed: $($_.Exception.Message)"
                [pscustomobject]@{
                    GpoId              = $gpo.Id
                    BaseName           = $baseName
                    HtmlFile           = $null
                    XmlFile            = $null
                    Hash               = $null
                    ComputerEnabled    = $null
                    UserEnabled        = $null
                    ComputerExtensions = @()
                    UserExtensions     = @()
                    IsEmpty            = $null
                    Links              = @()
                    Settings           = @()
                    Error              = $_.Exception.Message
                }
            }
        }
    } finally {
        # Also after Ctrl+C or an error, so the progress bar does not stay on the screen.
        Write-Progress -Activity $progressActivity -Completed
    }
}

function Backup-GPOSet {
    <#
    .SYNOPSIS
        Backs up all GPOs and returns the backup id and folder per GPO.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string]$Path,

        [string]$Comment = 'GPO documentation',
        [string]$Domain,
        [string]$Server
    )

    $common = @{}
    if ($Domain) { $common.Domain = $Domain }
    if ($Server) { $common.Server = $Server }
    $null = New-Item -ItemType Directory -Path $Path -Force

    foreach ($backup in (Backup-GPO -All -Path $Path -Comment $Comment @common -ErrorAction Stop)) {
        [pscustomobject]@{
            GpoId           = $backup.GpoId.ToString()
            BackupId        = $backup.Id.ToString()
            BackupDirectory = $backup.BackupDirectory
            BackupTime      = $backup.CreationTime
        }
    }
}

#endregion

#region Settings extraction and comparison

function Get-XmlLeafText {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [System.Xml.XmlNode]$Node,

        [string]$Path = '',

        [string[]]$SkipPath = @()
    )

    foreach ($attribute in @($Node.Attributes)) {
        if ($attribute.Name -match '^(xmlns|xsi:)') { continue }
        '{0}@{1}={2}' -f $Path, $attribute.LocalName, $attribute.Value
    }
    $children = @($Node.ChildNodes | Where-Object { $_.NodeType -eq 'Element' })
    if ($children.Count -eq 0) {
        $text = $Node.InnerText.Trim()
        if ($text -and $Path) { '{0}={1}' -f $Path, $text }
        return
    }
    foreach ($child in $children) {
        $childPath = if ($Path) { "$Path/$($child.LocalName)" } else { $child.LocalName }
        if ($SkipPath -contains $childPath) { continue }
        Get-XmlLeafText -Node $child -Path $childPath -SkipPath $SkipPath
    }
}

function ConvertTo-GPOSettingDetail {
    <#
    .SYNOPSIS
        Turns the flattened "path=value" lines of a setting into readable key/value pairs for the reports.
    .DESCRIPTION
        Drops technical noise that is useless for a reader (clsid, uid, image, changed, bypassErrors,
        GPOSettingOrder, status and the duplicate name), shortens the keys to the attribute or element name and
        translates well known preference values (action C/R/U/D, 0/1 flags). The unchanged flat Value of a
        setting row stays the basis of every comparison.
    .PARAMETER Line
        Lines as stored in the Lines property of a setting row (Get-GPOSettingRow).
    .OUTPUTS
        System.Management.Automation.PSCustomObject with Key and Value
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [AllowNull()]
        [AllowEmptyCollection()]
        [string[]]$Line = @()
    )

    $technical = 'clsid', 'uid', 'image', 'changed', 'bypassErrors', 'GPOSettingOrder', 'status'
    $flag = 'readOnly', 'archive', 'hidden', 'deleteFolder', 'deleteSubFolders', 'deleteFiles', 'deleteReadOnly',
    'deleteIgnoreErrors', 'disabled', 'noChange', 'neverExpires', 'acctDisabled', 'changeLogon', 'subFolders', 'recurse', 'overwrite'
    $gt = Get-GPOText
    $action = $gt.Action
    foreach ($entry in @($Line | Where-Object { $null -ne $_ })) {
        $separator = $entry.IndexOf('=')
        if ($separator -lt 1) {
            [pscustomobject]@{ Key = ''; Value = $entry }
            continue
        }
        $path = $entry.Substring(0, $separator)
        $value = $entry.Substring($separator + 1)
        $segments = @($path -split '[/@]' | Where-Object { $_ })
        $last = if ($segments.Count -gt 0) { $segments[-1] } else { $path }
        if ($technical -contains $last -or $path -eq '@name') { continue }
        $key = $last
        if ($path -notmatch '@' -and $segments.Count -ge 2 -and $last -in 'Name', 'Value', 'State', 'Text') {
            $key = '{0}/{1}' -f $segments[-2], $last
        }
        if ($key -eq 'action' -and $action.ContainsKey($value)) {
            $value = '{0} ({1})' -f $action[$value], $value
        } elseif ($flag -contains $key -and $value -in '0', '1') {
            $value = if ($value -eq '1') { $gt.Yes } else { $gt.No }
        }
        [pscustomobject]@{ Key = $key; Value = $value }
    }
}

function Get-GPOSettingCategory {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [string]$ExtensionName,

        [Parameter(Mandatory)]
        [string]$ItemName
    )

    if ($ItemName -eq 'Policy') { return 'Administrative Vorlagen' }
    switch -Regex ($ExtensionName) {
        '^Security$' { return 'Sicherheitseinstellungen' }
        '^Scripts$' { return 'Skripts' }
        '^Software Installation$' { return 'Softwareinstallation' }
        '^Folder Redirection$' { return 'Ordnerumleitung' }
        '^(Registry|Drive Maps|Files|Folders|Scheduled Tasks|Services|Shortcuts|Environment|Printers|Ini Files|Data Sources|Network Shares|Network Options|Power Options|Devices|Folder Options|Internet Settings|Start Menu|Regional Options|Local Users and Groups|Immediate Tasks)' {
            return 'Einstellungen (Preferences)'
        }
        default { return 'Windows-Einstellungen' }
    }
}

function Get-GPOSettingRow {
    <#
    .SYNOPSIS
        Flattens the settings of a Get-GPOReport XML into comparable rows.
    .DESCRIPTION
        Every setting becomes one row with Scope (Computer/User), Category (matches the documentation
        template), Extension, Setting and a flattened Value. The flattening is generic, so settings of
        every extension type are covered, but the Value text is technical (path=value pairs).
    .PARAMETER XmlText
        XML as returned by Get-GPOReport -ReportType Xml.
    .PARAMETER Source
        Optional label (e.g. the GPO name) stored in the Source column.
    .OUTPUTS
        System.Management.Automation.PSCustomObject
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string]$XmlText,

        [string]$Source = ''
    )

    $doc = [xml]$XmlText
    foreach ($scope in 'Computer', 'User') {
        $xpath = "/*[local-name()='GPO']/*[local-name()='$scope']/*[local-name()='ExtensionData']"
        foreach ($extensionData in $doc.SelectNodes($xpath)) {
            $nameNode = $extensionData.SelectSingleNode("*[local-name()='Name']")
            $extension = $extensionData.SelectSingleNode("*[local-name()='Extension']")
            if (-not $nameNode -or -not $extension) { continue }
            $extensionName = $nameNode.InnerText
            $used = @{}
            $emit = {
                param($settingName, $lines, $settingComment)
                $text = $lines -join '; '
                if ($text.Length -gt 3000) { $text = $text.Substring(0, 3000) + '...' }
                $uniqueKey = '{0}|{1}|{2}' -f $scope, $category, $settingName
                $used[$uniqueKey] = 1 + [int]$used[$uniqueKey]
                if ($used[$uniqueKey] -gt 1) { $settingName = '{0} #{1}' -f $settingName, $used[$uniqueKey] }
                [pscustomobject]@{
                    Scope     = $scope
                    Category  = $category
                    Extension = $extensionName
                    Setting   = $settingName
                    Value     = $text
                    Comment   = $settingComment
                    Lines     = @($lines)
                    Source    = $Source
                }
            }

            foreach ($item in @($extension.ChildNodes | Where-Object { $_.NodeType -eq 'Element' })) {
                $category = Get-GPOSettingCategory -ExtensionName $extensionName -ItemName $item.LocalName
                # Group Policy Preferences collections carry a clsid attribute, whatever the extension is called in the report.
                if ($item.Attributes -and $item.GetAttribute('clsid')) { $category = 'Einstellungen (Preferences)' }

                # Preference collections (Folders, Drive Maps, Registry, ...) hold several named items: one row per item.
                if ($category -eq 'Einstellungen (Preferences)') {
                    $named = @($item.ChildNodes | Where-Object { $_ -is [System.Xml.XmlElement] -and $_.GetAttribute('name') })
                    if ($named.Count -gt 0) {
                        foreach ($child in $named) {
                            & $emit ('{0}: {1}' -f $child.LocalName, $child.GetAttribute('name')) @(Get-XmlLeafText -Node $child) ''
                        }
                        continue
                    }
                }

                $skip = [System.Collections.Generic.List[string]]::new()
                $skip.AddRange([string[]]@('Explain', 'Supported', 'Category', 'Comment'))
                # Per-setting comment (the "Comment" field of an administrative template policy in the GPMC editor).
                $commentNode = $item.SelectSingleNode("*[local-name()='Comment']")
                $comment = if ($commentNode) { $commentNode.InnerText.Trim() } else { '' }

                $name = $null
                foreach ($candidate in 'Name', 'Display/Name', 'KeyName') {
                    $node = $item.SelectSingleNode(($candidate -split '/' | ForEach-Object { "*[local-name()='$_']" }) -join '/')
                    if ($node -and $node.InnerText.Trim()) {
                        $name = $node.InnerText.Trim()
                        $skip.Add($candidate)
                        break
                    }
                }
                # Items without a name of their own (for example SecurityOptions, advanced AuditSetting) get a stable name from
                # the leaf that identifies them. A running number would pair unrelated entries of two GPOs ("#3" with "#3").
                if (-not $name) {
                    foreach ($candidate in 'SystemAccessPolicyName', 'SubcategoryName', 'PolicyName', 'SubcategoryGuid') {
                        $node = $item.SelectSingleNode("*[local-name()='$candidate']")
                        if ($node -and $node.InnerText.Trim()) {
                            $target = $item.SelectSingleNode("*[local-name()='PolicyTarget']")
                            $qualifier = if ($target -and $target.InnerText.Trim() -and $candidate -like 'Subcategory*') { '{0}/' -f $target.InnerText.Trim() } else { '' }
                            $name = '{0}: {1}{2}' -f $item.LocalName, $qualifier, $node.InnerText.Trim()
                            $skip.Add($candidate)
                            break
                        }
                    }
                }
                if (-not $name -and $item.Attributes -and $item.GetAttribute('name')) { $name = $item.GetAttribute('name') }
                if (-not $name) { $name = $item.LocalName }

                if ($item.LocalName -eq 'Policy') {
                    $policyCategory = $item.SelectSingleNode("*[local-name()='Category']")
                    if ($policyCategory) { $name = '{0}\{1}' -f $policyCategory.InnerText.Trim(), $name }
                }

                & $emit $name @(Get-XmlLeafText -Node $item -SkipPath $skip) $comment
            }
        }
    }
}

function Compare-GPOSettingRow {
    <#
    .SYNOPSIS
        Compares two sets of setting rows (output of Get-GPOSettingRow).
    .PARAMETER IncludeSourceInKey
        Treat the same setting coming from different GPOs (Source) as different settings. Use this when
        the rows are aggregated from several GPOs, e.g. the applied GPOs of a server.
    .OUTPUTS
        PSCustomObject with Status OnlyInReference, OnlyInDifference, Different or Equal.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [AllowEmptyCollection()]
        [object[]]$ReferenceRow = @(),

        [AllowEmptyCollection()]
        [object[]]$DifferenceRow = @(),

        [switch]$IncludeEqual,
        [switch]$IncludeSourceInKey
    )

    $keyOf = {
        param($row)
        $key = '{0}|{1}|{2}' -f $row.Scope, $row.Category, $row.Setting
        if ($IncludeSourceInKey) { $key += '|' + $row.Source }
        $key
    }
    $reference = @{}
    # "Not configured" (State=NotConfigured) has no effect, so it counts like a setting that is not there.
    $isNotConfigured = { param($row) [string]$row.Value -match '^State=NotConfigured(;|$)' }
    foreach ($row in $ReferenceRow) { if (-not (& $isNotConfigured $row)) { $reference[(& $keyOf $row)] = $row } }
    $difference = @{}
    foreach ($row in $DifferenceRow) { if (-not (& $isNotConfigured $row)) { $difference[(& $keyOf $row)] = $row } }
    # The per-setting comment is part of the compared text, so a changed comment shows up as a difference.
    $textOf = {
        param($row)
        $comment = if ($row.PSObject.Properties['Comment']) { [string]$row.Comment } else { '' }
        if ($comment) { '{0} [Comment: {1}]' -f $row.Value, $comment } else { [string]$row.Value }
    }

    $result = foreach ($key in (@($reference.Keys) + @($difference.Keys) | Sort-Object -Unique)) {
        $a = $reference[$key]
        $b = $difference[$key]
        $status = if (-not $b) { 'OnlyInReference' }
        elseif (-not $a) { 'OnlyInDifference' }
        elseif ((& $textOf $a) -ne (& $textOf $b)) { 'Different' }
        else { 'Equal' }
        if ($status -eq 'Equal' -and -not $IncludeEqual) { continue }

        $source = if ($a) { $a } else { $b }
        [pscustomobject]@{
            Status           = $status
            Scope            = $source.Scope
            Category         = $source.Category
            Setting          = $source.Setting
            Source           = $source.Source
            ReferenceValue   = if ($a) { & $textOf $a } else { $null }
            DifferenceValue  = if ($b) { & $textOf $b } else { $null }
        }
    }
    $result | Sort-Object Scope, Category, Setting
}

function New-GPOComparePage {
    <#
    .SYNOPSIS
        Renders a comparison result (Compare-GPOSettingRow) as an HTML report.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [string]$ReferenceLabel,

        [Parameter(Mandatory)]
        [string]$DifferenceLabel,

        [AllowEmptyCollection()]
        [object[]]$Result = @(),

        [string]$Title = (Get-GPOText).CompareTitle
    )

    $gt = Get-GPOText
    $statusLabel = @{
        OnlyInReference  = $gt.CmpOnlyRef
        OnlyInDifference = $gt.CmpOnlyDiff
        Different        = $gt.CmpDifferent
        Equal            = $gt.CmpEqual
    }
    $statusClass = @{ OnlyInReference = 'warn'; OnlyInDifference = 'warn'; Different = 'finding'; Equal = 'ok' }
    $count = { param($s) @($Result | Where-Object { $_.Status -eq $s }).Count }

    $sb = [System.Text.StringBuilder]::new()
    [void]$sb.AppendLine("<h1>$(ConvertTo-HtmlText $Title)</h1>")
    [void]$sb.AppendLine('<table>')
    [void]$sb.AppendLine("<tr><td class=""k"">$($gt.LblRef)</td><td>$(ConvertTo-HtmlText $ReferenceLabel)</td></tr>")
    [void]$sb.AppendLine("<tr><td class=""k"">$($gt.LblCmp)</td><td>$(ConvertTo-HtmlText $DifferenceLabel)</td></tr>")
    [void]$sb.AppendLine("<tr><td class=""k"">$($gt.LblCreatedShort)</td><td>$(ConvertTo-HtmlText (Get-Date -Format $gt.DateFormat))</td></tr></table>")
    [void]$sb.AppendLine((('<div class="cards"><span><b>{0}</b>' + $gt.CardOnlyRef + '</span><span><b>{1}</b>' + $gt.CardOnlyDiff + '</span>' +
            '<span><b>{2}</b>' + $gt.CardDifferent + '</span><span><b>{3}</b>' + $gt.CardEqual + '</span></div>') -f
        (& $count 'OnlyInReference'), (& $count 'OnlyInDifference'), (& $count 'Different'), (& $count 'Equal')))

    if ($Result.Count -eq 0) {
        [void]$sb.AppendLine('<p class="ok finding">' + $gt.NoDifferences + '</p>')
    }
    foreach ($group in ($Result | Group-Object Scope, Category)) {
        $first = $group.Group[0]
        $scopeLabel = if ($first.Scope -eq 'Computer') { $gt.ScopeComputer } else { $gt.ScopeUser }
        [void]$sb.AppendLine("<h2>$scopeLabel - $(ConvertTo-HtmlText $first.Category)</h2>")
        [void]$sb.AppendLine('<table><tr><th>' + $gt.ColStatus + '</th><th>' + $gt.ColSetting + '</th><th>' + $gt.LblRef + '</th><th>' + $gt.LblCmp + '</th></tr>')
        foreach ($row in $group.Group) {
            $setting = ConvertTo-HtmlText $row.Setting
            if ($row.Source) { $setting += "<br><span class=""muted"">$(ConvertTo-HtmlText $row.Source)</span>" }
            [void]$sb.AppendLine(('<tr><td class="{0}">{1}</td><td>{2}</td><td>{3}</td><td>{4}</td></tr>' -f
                    $statusClass[$row.Status], $statusLabel[$row.Status], $setting,
                    (ConvertTo-HtmlText $row.ReferenceValue), (ConvertTo-HtmlText $row.DifferenceValue)))
        }
        [void]$sb.AppendLine('</table>')
    }
    ConvertTo-HtmlPage -Title $Title -Body $sb.ToString()
}

function Compare-GPO {
    <#
    .SYNOPSIS
        Compares the settings of two GPOs and optionally writes an HTML and CSV report.
    .DESCRIPTION
        Both GPOs are read from the same domain. Without -Domain this is the domain of the computer the
        tool runs on (not the domain of the logged-on account). Use -Credential to authenticate as an
        account from another forest, e.g. an admin forest account.
    .PARAMETER ReferenceName
        Display name of the reference GPO.
    .PARAMETER DifferenceName
        Display name of the GPO compared against the reference.
    .PARAMETER OutputPath
        Folder for GPOComparison_<timestamp>.html and .csv. Nothing is written when omitted.
    .PARAMETER Domain
        DNS name of the target domain. Default: domain of the local computer.
    .PARAMETER Server
        Domain controller to use. Default: located automatically.
    .PARAMETER Credential
        Account for the target domain (UPN or DOMAIN\user). Default: the current account.
    .PARAMETER IncludeEqual
        Also return settings that are identical.
    .PARAMETER SkipRegistryPol
        Do not include the registry values (registry.pol in SYSVOL) in the comparison.
    .PARAMETER Quiet
        Suppress the console summary of the differences. The result objects are still returned.
    .PARAMETER Language
        Language of the HTML report: de (German, default) or en (English).
    .EXAMPLE
        Compare-GPO -ReferenceName 'Baseline Win11' -DifferenceName 'Baseline Win11 (Test)' -OutputPath C:\Reports
    .EXAMPLE
        Compare-GPO -ReferenceName 'A' -DifferenceName 'B' -Domain customer.local -Credential (Get-Credential)
    .OUTPUTS
        System.Management.Automation.PSCustomObject
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$ReferenceName,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$DifferenceName,

        [ValidateScript({ Assert-FolderPath $_ })]
        [string]$OutputPath,

        [ValidateScript({ Assert-DnsHostName $_ 'domain name' })]
        [string]$Domain,

        [ValidateScript({ Assert-DnsHostName $_ 'server name' })]
        [string]$Server,

        [pscredential]$Credential,

        [switch]$IncludeEqual,
        [switch]$SkipRegistryPol,
        [switch]$Quiet,

        [ValidateSet('de', 'en')]
        [string]$Language = 'de'
    )

    Assert-ValidCredential -Credential $Credential
    if ($ReferenceName.Trim() -eq $DifferenceName.Trim()) {
        throw "ReferenceName and DifferenceName are the same GPO ('$ReferenceName'), there is nothing to compare."
    }
    if ($OutputPath) { $OutputPath = $PSCmdlet.GetUnresolvedProviderPathFromPSPath($OutputPath) }
    Import-GPORequiredModule -Name 'GroupPolicy'
    $target = Resolve-GPOTarget -Domain $Domain -Server $Server -Credential $Credential
    Write-Verbose "Target domain $($target.Domain) via $($target.Server)"
    $parameters = @{
        ReferenceName  = $ReferenceName
        DifferenceName = $DifferenceName
        OutputPath     = $OutputPath
        Domain         = $target.Domain
        Server         = $target.Server
        IncludeEqual   = $IncludeEqual
        SkipRegistryPol = $SkipRegistryPol
    }
    $previousLanguage = $script:ReportLanguage
    $script:ReportLanguage = $Language
    try {
        $result = @(Invoke-AsCredential -Credential $Credential -ArgumentList (, $parameters) -ScriptBlock {
                param($p)
                Invoke-GPOCompareCore @p
            })
    } finally {
        $script:ReportLanguage = $previousLanguage
    }
    if (-not $Quiet) {
        Show-GPOSettingComparison -Result $result -ReferenceLabel ('{0} ({1})' -f $ReferenceName, $target.Domain) `
            -DifferenceLabel ('{0} ({1})' -f $DifferenceName, $target.Domain)
    }
    $result
}

function Get-GPOReportRegistryRow {
    # Registry values (registry.pol in SYSVOL) of the GPO described by a native XML report; empty when the report has no id.
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$XmlText,
        [Parameter(Mandatory)][string]$Domain,
        [Parameter(Mandatory)][string]$Server,
        [string]$Source = ''
    )

    $doc = [xml]$XmlText
    $idNode = $doc.SelectSingleNode("/*[local-name()='GPO']/*[local-name()='Identifier']/*[local-name()='Identifier']")
    if (-not $idNode -or -not $idNode.InnerText) { return }
    $policiesPath = '\\{0}\SYSVOL\{1}\Policies' -f $Server.Trim(), $Domain.Trim()
    try {
        Get-GPORegistrySettingRow -GpoId $idNode.InnerText.Trim().Trim('{', '}') -PoliciesPath $policiesPath -Source $Source
    } catch {
        Write-Warning "Registry values could not be read, they are not part of the comparison: $($_.Exception.Message)"
    }
}

function Invoke-GPOCompareCore {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$ReferenceName,
        [Parameter(Mandatory)][string]$DifferenceName,
        [string]$OutputPath,
        [Parameter(Mandatory)][string]$Domain,
        [Parameter(Mandatory)][string]$Server,
        [switch]$IncludeEqual,
        [switch]$SkipRegistryPol
    )

    $common = @{ Domain = $Domain; Server = $Server }

    $rowsOf = {
        param($name)
        $xml = Get-GPOReport -Name $name -ReportType Xml @common -ErrorAction Stop
        @(Get-GPOSettingRow -XmlText $xml)
        if (-not $SkipRegistryPol) { @(Get-GPOReportRegistryRow -XmlText $xml @common) }
    }
    $result = @(Compare-GPOSettingRow -ReferenceRow (& $rowsOf $ReferenceName) `
            -DifferenceRow (& $rowsOf $DifferenceName) -IncludeEqual:$IncludeEqual)

    if ($OutputPath) {
        $null = New-Item -ItemType Directory -Path $OutputPath -Force
        $stem = Join-Path $OutputPath ('GPOComparison_{0}' -f (Get-Date -Format 'yyyyMMdd-HHmmss'))
        Write-Utf8File -Path "$stem.html" -Content (New-GPOComparePage -ReferenceLabel $ReferenceName `
                -DifferenceLabel $DifferenceName -Result $result -Title ((Get-GPOText).CompareTitleDomain -f $Domain))
        Write-CsvFile -Path "$stem.csv" -InputObject $result
        Write-Verbose "Report written to $stem.html"
    }
    $result
}

function Resolve-GPOReportSource {
    # Reads a GPO report XML file or a GPO backup folder (gpreport.xml, optionally DomainSysvol\GPO with registry.pol).
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][string]$Path)

    $item = Get-Item -LiteralPath $Path -ErrorAction Stop
    $contentFolder = $null
    if ($item.PSIsContainer) {
        $xmlFile = Join-Path $item.FullName 'gpreport.xml'
        if (-not (Test-Path -LiteralPath $xmlFile)) {
            throw "'$Path' contains no gpreport.xml. Specify a GPO backup folder ({GUID}) or a GPO report XML file."
        }
        $candidate = Join-Path $item.FullName 'DomainSysvol\GPO'
        if (Test-Path -LiteralPath $candidate) { $contentFolder = $candidate }
    } else {
        $xmlFile = $item.FullName
    }
    $text = Get-Content -LiteralPath $xmlFile -Raw -ErrorAction Stop
    try {
        $doc = [xml]$text
    } catch {
        throw "'$xmlFile' is not a valid XML file: $($_.Exception.Message)"
    }
    $nameNode = $doc.SelectSingleNode("/*[local-name()='GPO']/*[local-name()='Name']")
    if (-not $nameNode) { throw "'$xmlFile' is not a GPO report (no GPO/Name element)." }
    [pscustomobject]@{ Xml = $text; Name = $nameNode.InnerText; ContentFolder = $contentFolder; File = $xmlFile }
}

function Compare-GPOReportFile {
    <#
    .SYNOPSIS
        Compares the settings of two GPOs from report XML files or GPO backup folders (offline, no domain needed).
    .DESCRIPTION
        Works without a domain, a domain controller or the GroupPolicy module. Typical uses: compare a GPO against a
        Microsoft security baseline or a GPO backup, or compare the GPO as it was in an old backup with the current
        report. Each path is either
        - a GPO report XML file (Get-GPOReport -ReportType Xml, or <run>\Reports\*.xml of New-GPODocumentation), or
        - a GPO backup folder ({GUID} with gpreport.xml, as written by Backup-GPO and in Microsoft baselines).
        The registry values (registry.pol) are included when a backup folder contains them (DomainSysvol\GPO);
        a report XML file alone does not contain registry keys and value names.
    .PARAMETER ReferencePath
        Report XML file or backup folder of the reference GPO.
    .PARAMETER DifferencePath
        Report XML file or backup folder of the GPO compared against the reference.
    .PARAMETER OutputPath
        Folder for GPOComparison_<timestamp>.html and .csv. Nothing is written when omitted.
    .PARAMETER IncludeEqual
        Also return settings that are identical.
    .PARAMETER SkipRegistryPol
        Do not include the registry values (registry.pol) of backup folders.
    .PARAMETER Quiet
        Suppress the console summary of the differences. The result objects are still returned.
    .PARAMETER Language
        Language of the HTML report: de (German, default) or en (English).
    .EXAMPLE
        Compare-GPOReportFile -ReferencePath '.\Baseline\GPOs\{GUID}' -DifferencePath '.\Backup\{GUID}' -OutputPath C:\Reports
    .EXAMPLE
        Compare-GPOReportFile -ReferencePath .\old\Reports\Baseline.xml -DifferencePath .\new\Reports\Baseline.xml
    .OUTPUTS
        System.Management.Automation.PSCustomObject
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [ValidateScript({ if (Test-Path -LiteralPath $_) { $true } else { throw "The path '$_' does not exist." } })]
        [string]$ReferencePath,

        [Parameter(Mandatory)]
        [ValidateScript({ if (Test-Path -LiteralPath $_) { $true } else { throw "The path '$_' does not exist." } })]
        [string]$DifferencePath,

        [ValidateScript({ Assert-FolderPath $_ })]
        [string]$OutputPath,

        [switch]$IncludeEqual,
        [switch]$SkipRegistryPol,
        [switch]$Quiet,

        [ValidateSet('de', 'en')]
        [string]$Language = 'de'
    )

    $referenceFull = (Resolve-Path -LiteralPath $ReferencePath).ProviderPath.TrimEnd('\', '/')
    $differenceFull = (Resolve-Path -LiteralPath $DifferencePath).ProviderPath.TrimEnd('\', '/')
    if ($referenceFull -eq $differenceFull) {
        throw "ReferencePath and DifferencePath are the same ('$ReferencePath'), there is nothing to compare."
    }
    if ($OutputPath) { $OutputPath = $PSCmdlet.GetUnresolvedProviderPathFromPSPath($OutputPath) }

    $reference = Resolve-GPOReportSource -Path $referenceFull
    $difference = Resolve-GPOReportSource -Path $differenceFull
    $rowsOf = {
        param($source)
        @(Get-GPOSettingRow -XmlText $source.Xml)
        if (-not $SkipRegistryPol -and $source.ContentFolder) { @(Get-GPORegistryFolderRow -Folder $source.ContentFolder) }
    }
    $result = @(Compare-GPOSettingRow -ReferenceRow (& $rowsOf $reference) -DifferenceRow (& $rowsOf $difference) -IncludeEqual:$IncludeEqual)

    $referenceLabel = $reference.Name
    $differenceLabel = $difference.Name
    if ($referenceLabel -eq $differenceLabel) {
        $referenceLabel = '{0} ({1})' -f $referenceLabel, (Split-Path -Path $referenceFull -Leaf)
        $differenceLabel = '{0} ({1})' -f $differenceLabel, (Split-Path -Path $differenceFull -Leaf)
    }
    if ($OutputPath) {
        $null = New-Item -ItemType Directory -Path $OutputPath -Force
        $stem = Join-Path $OutputPath ('GPOComparison_{0}' -f (Get-Date -Format 'yyyyMMdd-HHmmss'))
        $previousLanguage = $script:ReportLanguage
        $script:ReportLanguage = $Language
        try {
            Write-Utf8File -Path "$stem.html" -Content (New-GPOComparePage -ReferenceLabel $referenceLabel `
                    -DifferenceLabel $differenceLabel -Result $result -Title (Get-GPOText).CompareTitleFiles)
        } finally {
            $script:ReportLanguage = $previousLanguage
        }
        Write-CsvFile -Path "$stem.csv" -InputObject $result
        Write-Verbose "Report written to $stem.html"
    }
    if (-not $Quiet) {
        Show-GPOSettingComparison -Result $result -ReferenceLabel $referenceLabel -DifferenceLabel $differenceLabel
    }
    $result
}

function Get-AppliedGroupPolicies {
    <#
    .SYNOPSIS
        Enumerates the GPOs applied to the computer part of a server (Resultant Set of Policy).
    .PARAMETER ServerName
        Member server to query (remote RSoP needs WMI/RPC access). Host name or FQDN.
    .PARAMETER DomainName
        Domain of the server. Used to qualify a plain host name as domain\computer, because
        Get-GPResultantSetOfPolicy has no -Domain parameter. Ignored when ServerName already
        contains a domain (FQDN or domain\computer).
    .OUTPUTS
        PSCustomObject with GPOName and GPOID.
    .EXAMPLE
        Get-AppliedGroupPolicies -ServerName Server01 -DomainName example.com
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [ValidateScript({ Assert-ComputerName $_ })]
        [string]$ServerName,

        [ValidateScript({ Assert-DnsHostName $_ 'domain name' })]
        [string]$DomainName
    )

    Import-GPORequiredModule -Name 'GroupPolicy'
    $ServerName = $ServerName.Trim()
    $computer = if ($DomainName -and $ServerName -notmatch '[\\.]') { '{0}\{1}' -f $DomainName.Trim(), $ServerName } else { $ServerName }
    $tempFile = Join-Path ([System.IO.Path]::GetTempPath()) ('rsop_{0}.xml' -f [guid]::NewGuid())
    try {
        # Get-GPResultantSetOfPolicy only writes to a file (-Path is mandatory).
        $null = Get-GPResultantSetOfPolicy -Computer $computer -ReportType Xml -Path $tempFile -ErrorAction Stop
        $doc = [xml](Get-Content -LiteralPath $tempFile -Raw -ErrorAction Stop)
    } catch {
        # Parameter binding errors are statement-terminating only, so stop explicitly instead of continuing.
        throw "RSoP of '$computer' could not be read: $($_.Exception.Message)"
    } finally {
        Remove-Item -LiteralPath $tempFile -ErrorAction SilentlyContinue
    }

    $xpath = "//*[local-name()='ComputerResults']/*[local-name()='GPO']"
    foreach ($node in $doc.SelectNodes($xpath)) {
        $allowed = $node.SelectSingleNode("*[local-name()='FilterAllowed']")
        $denied = $node.SelectSingleNode("*[local-name()='AccessDenied']")
        if (($allowed -and $allowed.InnerText -eq 'false') -or ($denied -and $denied.InnerText -eq 'true')) { continue }
        $identifier = $node.SelectSingleNode("*[local-name()='Path']/*[local-name()='Identifier']")
        [pscustomobject]@{
            GPOName = $node.SelectSingleNode("*[local-name()='Name']").InnerText
            GPOID   = if ($identifier) { $identifier.InnerText.Trim('{', '}').ToLowerInvariant() } else { $null }
        }
    }
}

function Get-GroupPolicySettings {
    <#
    .SYNOPSIS
        Returns the settings of the given GPOs as comparable rows (Source = GPO name).
    .PARAMETER AppliedGPOs
        Objects with GPOName and GPOID, e.g. from Get-AppliedGroupPolicies.
    .PARAMETER Domain
        Domain that holds the GPOs. Default: domain of the local computer.
    .PARAMETER Server
        Domain controller to use.
    .PARAMETER SkipRegistryPol
        Do not add the registry values (registry.pol in SYSVOL) of the GPOs.
    .OUTPUTS
        PSCustomObject as returned by Get-GPOSettingRow.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$AppliedGPOs,

        [ValidateScript({ Assert-DnsHostName $_ 'domain name' })]
        [string]$Domain,

        [ValidateScript({ Assert-DnsHostName $_ 'server name' })]
        [string]$Server,

        [switch]$SkipRegistryPol
    )

    Import-GPORequiredModule -Name 'GroupPolicy'
    if (-not $Domain -and -not $Server) {
        $Domain = (Resolve-GPOTarget).Domain
    }
    $common = @{}
    if ($Domain) { $common.Domain = $Domain }
    if ($Server) { $common.Server = $Server }
    # The domain name resolves to a domain controller (\\domain\SYSVOL), so it also works without -Server.
    $sysvolServer = if ($Server) { $Server } else { $Domain }
    foreach ($gpo in $AppliedGPOs) {
        $xml = Get-GPOReport -Guid $gpo.GPOID -ReportType Xml @common -ErrorAction Stop
        Get-GPOSettingRow -XmlText $xml -Source $gpo.GPOName
        if (-not $SkipRegistryPol -and $Domain) {
            Get-GPOReportRegistryRow -XmlText $xml -Domain $Domain -Server $sysvolServer -Source $gpo.GPOName
        }
    }
}

function Compare-GroupPolicySettings {
    <#
    .SYNOPSIS
        Compares the Group Policy settings that apply to two member servers.
    .DESCRIPTION
        Runs on ONE admin host and queries both servers remotely; nothing is executed on the servers. For each server
        the list of GPOs that apply to its computer configuration is read with a remote Resultant Set of Policy
        (WMI/DCOM, needs local administrator rights on the server). The settings of those GPOs are then read from
        the domain controller (Active Directory and SYSVOL), so the result shows what the GPOs currently define,
        not what the server last processed. The user configuration and local policies are not included.
        Both servers must be in the same domain (-DomainName, -Server and -Credential apply to both).
        Without -DomainName the domain of the computer the tool runs on is used. Use -Credential to
        authenticate as an account from another forest (admin forest); it needs administrator rights on both
        servers and read access to the GPOs.
    .PARAMETER ServerName1
        Reference server.
    .PARAMETER ServerName2
        Server compared against the reference.
    .PARAMETER DomainName
        Domain of both servers. Default: domain of the local computer.
    .PARAMETER Server
        Domain controller used to read the GPOs. Default: located automatically.
    .PARAMETER Credential
        Account for the target domain (UPN or DOMAIN\user). Default: the current account.
    .PARAMETER OutputFilePath
        CSV file for the differences. A .html file with the same name is written next to it.
    .PARAMETER SkipRegistryPol
        Do not include the registry values (registry.pol in SYSVOL) in the comparison.
    .PARAMETER Quiet
        Suppress the console summary of the differences. The result objects are still returned.
    .PARAMETER Language
        Language of the HTML report: de (German, default) or en (English).
    .EXAMPLE
        Compare-GroupPolicySettings -ServerName1 Server01 -ServerName2 Server02 -DomainName example.com `
            -Credential (Get-Credential) -OutputFilePath C:\Reports\GPOComparison.csv
    .OUTPUTS
        PSCustomObject with the differences.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [ValidateScript({ Assert-ComputerName $_ })]
        [string]$ServerName1,

        [Parameter(Mandatory)]
        [ValidateScript({ Assert-ComputerName $_ })]
        [string]$ServerName2,

        [ValidateScript({ Assert-DnsHostName $_ 'domain name' })]
        [string]$DomainName,

        [ValidateScript({ Assert-DnsHostName $_ 'server name' })]
        [string]$Server,

        [pscredential]$Credential,

        [ValidateScript({ Assert-NewFilePath $_ })]
        [string]$OutputFilePath,

        [switch]$SkipRegistryPol,
        [switch]$Quiet,

        [ValidateSet('de', 'en')]
        [string]$Language = 'de'
    )

    Assert-ValidCredential -Credential $Credential
    if ($ServerName1.Trim() -eq $ServerName2.Trim()) {
        throw "ServerName1 and ServerName2 are the same server ('$ServerName1'), there is nothing to compare."
    }
    if ($OutputFilePath) { $OutputFilePath = $PSCmdlet.GetUnresolvedProviderPathFromPSPath($OutputFilePath) }
    Import-GPORequiredModule -Name 'GroupPolicy'
    $target = Resolve-GPOTarget -Domain $DomainName -Server $Server -Credential $Credential
    Write-Verbose "Target domain $($target.Domain) via $($target.Server)"
    $parameters = @{ ServerName1 = $ServerName1; ServerName2 = $ServerName2; Domain = $target.Domain; Server = $target.Server; SkipRegistryPol = $SkipRegistryPol }
    $result = @(Invoke-AsCredential -Credential $Credential -ArgumentList (, $parameters) -ScriptBlock {
            param($p)
            $read = {
                param($serverName)
                $applied = @(Get-AppliedGroupPolicies -ServerName $serverName -DomainName $p.Domain)
                @(Get-GroupPolicySettings -AppliedGPOs $applied -Domain $p.Domain -Server $p.Server -SkipRegistryPol:$p.SkipRegistryPol)
            }
            $settings1 = & $read $p.ServerName1
            $settings2 = & $read $p.ServerName2
            Compare-GPOSettingRow -ReferenceRow $settings1 -DifferenceRow $settings2 -IncludeSourceInKey
        })
    $DomainName = $target.Domain

    if ($OutputFilePath) {
        $folder = Split-Path -Path $OutputFilePath -Parent
        if ($folder) { $null = New-Item -ItemType Directory -Path $folder -Force }
        Write-CsvFile -Path $OutputFilePath -InputObject $result
        $htmlPath = [System.IO.Path]::ChangeExtension($OutputFilePath, 'html')
        $previousLanguage = $script:ReportLanguage
        $script:ReportLanguage = $Language
        try {
            Write-Utf8File -Path $htmlPath -Content (New-GPOComparePage -ReferenceLabel $ServerName1 `
                    -DifferenceLabel $ServerName2 -Result $result -Title ((Get-GPOText).CompareTitleServers -f $DomainName))
        } finally {
            $script:ReportLanguage = $previousLanguage
        }
        Write-Verbose "Comparison written to $OutputFilePath and $htmlPath"
    }
    if (-not $Quiet) {
        Show-GPOSettingComparison -Result $result -ReferenceLabel $ServerName1 -DifferenceLabel $ServerName2
        if ($OutputFilePath) { Write-ConsoleLine ('  Report: {0}' -f $htmlPath) 'Cyan'; Write-ConsoleLine '' }
    }
    $result
}

#endregion

#region Analysis

function ConvertTo-GPOLinkRow {
    <#
    .SYNOPSIS
        Flattens the link targets (domain, OUs, sites) into one row per GPO link.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Container
    )

    foreach ($c in $Container) {
        foreach ($link in $c.Links) {
            [pscustomobject]@{
                Scope             = $c.Scope
                TargetName        = $c.Name
                Target            = $c.DistinguishedName
                InheritanceBlocked = $c.BlockInheritance
                Order             = $link.Order
                GpoId             = $link.GpoId
                GpoName           = $link.GpoName
                Enabled           = $link.Enabled
                Enforced          = $link.Enforced
            }
        }
    }
}

function Get-GPOEffectiveOrder {
    <#
    .SYNOPSIS
        Computes the GPO precedence (1 = wins) for the domain and every OU.
    .DESCRIPTION
        Enforced links first (higher link target wins, then Link Order), followed by non-enforced links
        (closest link target wins, then Link Order). Block Inheritance stops non-enforced links of parents.
        Disabled links are ignored. Site links, security filtering and WMI filters are NOT considered.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Container
    )

    $nodes = @($Container | Where-Object { $_.Scope -ne 'Site' })
    $byDn = @{}
    foreach ($node in $nodes) { $byDn[$node.DistinguishedName.ToLowerInvariant()] = $node }

    foreach ($target in $nodes) {
        $chain = [System.Collections.Generic.List[object]]::new()
        $current = $target
        while ($current) {
            $chain.Add($current)
            $parentDn = $current.ParentDistinguishedName
            $current = if ($parentDn) { $byDn[$parentDn.ToLowerInvariant()] } else { $null }
        }

        $ordered = [System.Collections.Generic.List[object]]::new()
        for ($i = $chain.Count - 1; $i -ge 0; $i--) {
            foreach ($link in ($chain[$i].Links | Where-Object { $_.Enabled -and $_.Enforced } | Sort-Object Order)) {
                $ordered.Add([pscustomobject]@{ Container = $chain[$i]; Link = $link })
            }
        }
        foreach ($node in $chain) {
            foreach ($link in ($node.Links | Where-Object { $_.Enabled -and -not $_.Enforced } |
                        Sort-Object Order)) {
                $ordered.Add([pscustomobject]@{ Container = $node; Link = $link })
            }
            if ($node.BlockInheritance) { break }
        }

        $precedence = 0
        foreach ($entry in $ordered) {
            $precedence++
            [pscustomobject]@{
                Target     = $target.DistinguishedName
                TargetName = $target.Name
                Precedence = $precedence
                GpoId      = $entry.Link.GpoId
                GpoName    = $entry.Link.GpoName
                LinkedAt   = $entry.Container.DistinguishedName
                LinkOrder  = $entry.Link.Order
                Enforced   = $entry.Link.Enforced
            }
        }
    }
}

function Get-GPOWmiFilterInventory {
    <#
    .SYNOPSIS
        Reads the WMI filters of a domain (id, name, description and the WQL rules).
    .DESCRIPTION
        The filters are AD objects (msWMI-Som in CN=SOM,CN=WMIPolicy,CN=System). Get-GPO only returns their name, the
        WQL query and namespace are read from msWMI-Parm2. A filter with several rules applies when ALL rules match.
    .PARAMETER Domain
        DNS name of the domain. Defaults to the domain of the current user.
    .PARAMETER Server
        Optional domain controller to query.
    .OUTPUTS
        System.Management.Automation.PSCustomObject with Id, Name, Description, Rule (Namespace, Query)
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [string]$Domain,
        [string]$Server
    )

    $adc = @{}
    if ($Server) { $adc.Server = $Server } elseif ($Domain) { $adc.Server = $Domain }
    $base = 'CN=SOM,CN=WMIPolicy,CN=System,{0}' -f (Get-ADDomain @adc -ErrorAction Stop).DistinguishedName
    foreach ($object in @(Get-ADObject -SearchBase $base -SearchScope OneLevel -LDAPFilter '(objectClass=msWMI-Som)' `
                -Properties 'msWMI-ID', 'msWMI-Name', 'msWMI-Parm1', 'msWMI-Parm2' @adc -ErrorAction Stop)) {
        $rules = ConvertFrom-GPOWmiFilterRule -Text ([string]$object.'msWMI-Parm2')
        [pscustomobject]@{
            Id          = ([string]$object.'msWMI-ID').Trim('{', '}').ToLowerInvariant()
            Name        = [string]$object.'msWMI-Name'
            Description = [string]$object.'msWMI-Parm1'
            Rule        = @($rules)
        }
    }
}

function ConvertFrom-GPOWmiFilterRule {
    # Splits msWMI-Parm2 ("1;<count>;<n>;<len>;WQL;<namespace>;<query>;...") into one object per WQL rule.
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([AllowEmptyString()][AllowNull()][string]$Text)

    if ([string]::IsNullOrWhiteSpace($Text)) { return }
    $pattern = '\d+;\d+;WQL;(?<ns>[^;]+);(?<query>.*?);(?=\d+;\d+;WQL;|\s*$)'
    foreach ($match in [regex]::Matches($Text, $pattern, [System.Text.RegularExpressions.RegexOptions]::Singleline)) {
        [pscustomobject]@{ Namespace = $match.Groups['ns'].Value.Trim(); Query = $match.Groups['query'].Value.Trim() }
    }
}

function Test-GPOWmiFilter {
    <#
    .SYNOPSIS
        Runs the WQL rules of a WMI filter on a computer.
    .DESCRIPTION
        Result is $true when every rule returns at least one instance, $false when a rule returns none and $null when
        the computer could not be queried (not reachable, access denied, invalid query). A filter that cannot be
        evaluated must never be treated as "does not apply".
    .PARAMETER Rule
        Objects with Namespace and Query (Get-GPOWmiFilterInventory).
    .PARAMETER ComputerName
        Computer to query (CIM over WinRM or DCOM, needs local administrator rights).
    .OUTPUTS
        System.Management.Automation.PSCustomObject with Result and Error
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Rule,

        [Parameter(Mandatory)]
        [string]$ComputerName
    )

    foreach ($entry in $Rule) {
        try {
            $hit = @(Get-CimInstance -ComputerName $ComputerName -Namespace $entry.Namespace -Query $entry.Query -ErrorAction Stop)
        } catch {
            return [pscustomobject]@{ Result = $null; Error = $_.Exception.Message }
        }
        if ($hit.Count -eq 0) { return [pscustomobject]@{ Result = $false; Error = '' } }
    }
    [pscustomobject]@{ Result = $true; Error = '' }
}

function Get-GPOComputerContext {
    <#
    .SYNOPSIS
        Reads the AD data of a computer that decides which GPOs apply: distinguished name, SID and all group SIDs.
    .DESCRIPTION
        The group SIDs come from the constructed attribute tokenGroups (nested groups and the primary group included).
        Everyone and Authenticated Users are added, they are not part of tokenGroups.
    .PARAMETER ComputerName
        Computer name or DNS host name.
    .PARAMETER Domain
        DNS name of the domain. Defaults to the domain of the current user.
    .PARAMETER Server
        Optional domain controller to query.
    .OUTPUTS
        System.Management.Automation.PSCustomObject
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string]$ComputerName,

        [string]$Domain,
        [string]$Server
    )

    $adc = @{}
    if ($Server) { $adc.Server = $Server } elseif ($Domain) { $adc.Server = $Domain }
    $short = ($ComputerName.Trim() -split '\.')[0]
    $escape = { param($text) [regex]::Replace($text, '[\\*()\x00]', { param($m) '\{0:x2}' -f [int][char]$m.Value }) }
    $filter = '(&(objectCategory=computer)(|(name={0})(dNSHostName={1})))' -f (& $escape $short), (& $escape $ComputerName.Trim())
    # tokenGroups is a constructed attribute that AD only returns for a base search: find the object first, then read it by identity.
    $found = @(Get-ADComputer -LDAPFilter $filter -Properties DNSHostName, OperatingSystem, PrimaryGroupID @adc -ErrorAction Stop) | Select-Object -First 1
    if (-not $found) { throw "Computer '$ComputerName' was not found in Active Directory." }
    $computer = Get-ADComputer -Identity ([string]$found.DistinguishedName) -Properties tokenGroups, DNSHostName, OperatingSystem, PrimaryGroupID @adc -ErrorAction Stop

    $sid = @('S-1-1-0', 'S-1-5-11', [string]$computer.SID)
    $sid += @($computer.tokenGroups | ForEach-Object { [string]$_ })
    [pscustomobject]@{
        Name              = [string]$computer.Name
        DnsHostName       = [string]$computer.DNSHostName
        DistinguishedName = [string]$computer.DistinguishedName
        OperatingSystem   = [string]$computer.OperatingSystem
        IsDomainController = [bool]([int]$computer.PrimaryGroupID -eq 516)
        Sid               = @($sid | Where-Object { $_ } | Select-Object -Unique)
    }
}

function Test-GPOSecurityFilter {
    <#
    .SYNOPSIS
        Decides from the permissions of a GPO whether it applies to a computer or user (security filtering).
    .DESCRIPTION
        A GPO applies when one of the SIDs of the computer or user has "Apply group policy" (GpoApply, which includes
        read) and none of them is denied GpoApply or GpoRead. A deny entry always wins. Edit rights alone do not make a
        GPO apply.
    .PARAMETER Permission
        Permissions as stored in the inventory (Sid, Name, Permission, Denied).
    .PARAMETER Sid
        All SIDs of the computer or user (Get-GPOComputerContext, Get-GPOUserContext).
    .PARAMETER Kind
        Computer (default) or User, only used for the wording of the reason.
    .OUTPUTS
        System.Management.Automation.PSCustomObject with Applies and Reason
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [AllowEmptyCollection()]
        [object[]]$Permission = @(),

        [Parameter(Mandatory)]
        [string[]]$Sid,

        [ValidateSet('Computer', 'User')]
        [string]$Kind = 'Computer'
    )

    $mine = @($Permission | Where-Object { $_.Sid -and $_.Sid -in $Sid })
    $denied = @($mine | Where-Object { $_.Denied -and $_.Permission -in 'GpoApply', 'GpoRead' } | Select-Object -First 1)
    if ($denied.Count -gt 0) {
        return [pscustomobject]@{ Applies = $false; Certain = $true; Reason = 'Apply or read denied for {0}' -f $denied[0].Name }
    }
    $allowed = @($mine | Where-Object { -not $_.Denied -and $_.Permission -eq 'GpoApply' } | Select-Object -First 1)
    if ($allowed.Count -gt 0) {
        return [pscustomobject]@{ Applies = $true; Certain = $true; Reason = 'Apply allowed for {0}' -f $allowed[0].Name }
    }
    # GPMC shows a trustee with a combination of rights (for example Edit plus Apply) as "Custom"; the apply right cannot be read from that level.
    $custom = @($mine | Where-Object { -not $_.Denied -and $_.Permission -eq 'GpoCustom' } | Select-Object -First 1)
    if ($custom.Count -gt 0) {
        return [pscustomobject]@{ Applies = $true; Certain = $false; Reason = 'Custom permissions for {0}: whether Apply is included cannot be read' -f $custom[0].Name }
    }
    [pscustomobject]@{ Applies = $false; Certain = $true; Reason = 'The {0} is not in the security filtering' -f $Kind.ToLowerInvariant() }
}

function Get-GPOUserContext {
    <#
    .SYNOPSIS
        Reads the AD data of a user that decides which GPOs apply: distinguished name, SID and all group SIDs.
    .DESCRIPTION
        Same as Get-GPOComputerContext for a user account (sAMAccountName or user principal name). The group SIDs come
        from tokenGroups; Everyone and Authenticated Users are added.
    .PARAMETER UserName
        sAMAccountName or user principal name.
    .PARAMETER Domain
        DNS name of the domain. Defaults to the domain of the current user.
    .PARAMETER Server
        Optional domain controller to query.
    .OUTPUTS
        System.Management.Automation.PSCustomObject
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string]$UserName,

        [string]$Domain,
        [string]$Server
    )

    $adc = @{}
    if ($Server) { $adc.Server = $Server } elseif ($Domain) { $adc.Server = $Domain }
    $escape = { param($text) [regex]::Replace($text, '[\\*()\x00]', { param($m) '\{0:x2}' -f [int][char]$m.Value }) }
    $name = & $escape $UserName.Trim()
    $filter = '(&(objectCategory=person)(objectClass=user)(|(sAMAccountName={0})(userPrincipalName={0})))' -f $name
    $found = @(Get-ADUser -LDAPFilter $filter -Properties UserPrincipalName @adc -ErrorAction Stop) | Select-Object -First 1
    if (-not $found) { throw "User '$UserName' was not found in Active Directory." }
    $user = Get-ADUser -Identity ([string]$found.DistinguishedName) -Properties tokenGroups, UserPrincipalName @adc -ErrorAction Stop

    $sid = @('S-1-1-0', 'S-1-5-11', [string]$user.SID)
    $sid += @($user.tokenGroups | ForEach-Object { [string]$_ })
    [pscustomobject]@{
        Name              = [string]$user.SamAccountName
        DnsHostName       = ''
        DistinguishedName = [string]$user.DistinguishedName
        OperatingSystem   = ''
        IsDomainController = $false
        Sid               = @($sid | Where-Object { $_ } | Select-Object -Unique)
    }
}

function Get-GPOAppliedPolicy {
    <#
    .SYNOPSIS
        Lists the GPOs that really apply to one computer or user, in precedence order.
    .DESCRIPTION
        Starts from the modeled precedence of the OU that holds the computer or user (the closest domain or OU when the
        object is in a container such as CN=Computers or CN=Users) and then applies what the OU model cannot know: a disabled
        computer or user configuration, security filtering for this computer or user (including nested groups and deny
        entries) and the WMI filter. A WMI filter is only evaluated for computers and with -EvaluateWmi; otherwise the GPO
        is marked Conditional (it counts as applied, but the result depends on the filter). A filter that cannot be
        evaluated is also Conditional, never silently "not applied". Site links are not part of the model. Precedence is
        numbered again among the GPOs that apply or may apply (1 wins).
    .PARAMETER Principal
        Object from Get-GPOComputerContext or Get-GPOUserContext (Name, DnsHostName, DistinguishedName, Sid).
    .PARAMETER Scope
        Computer (default) evaluates the computer configuration of the GPOs, User the user configuration.
    .PARAMETER EffectiveOrder
        Output of Get-GPOEffectiveOrder (or EffectivePolicy.csv of a run).
    .PARAMETER ContainerDn
        Distinguished names of the domain and all OUs (nodes of the link model).
    .PARAMETER Inventory
        Output of Get-GPOInventory (or Inventory.csv plus Permissions).
    .PARAMETER WmiFilter
        Output of Get-GPOWmiFilterInventory.
    .PARAMETER EvaluateWmi
        Run the WQL rules of the WMI filters on the computer.
    .OUTPUTS
        System.Management.Automation.PSCustomObject
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Principal,

        [ValidateSet('Computer', 'User')]
        [string]$Scope = 'Computer',

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$EffectiveOrder,

        [Parameter(Mandatory)]
        [string[]]$ContainerDn,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Inventory,

        [AllowEmptyCollection()]
        [object[]]$WmiFilter = @(),

        [switch]$EvaluateWmi
    )

    $known = @{}
    foreach ($dn in $ContainerDn) { $known[$dn.ToLowerInvariant()] = $dn }
    $target = $null
    $parent = Get-ParentDistinguishedName -DistinguishedName $Principal.DistinguishedName
    while ($parent -and -not $target) {
        if ($known.ContainsKey($parent.ToLowerInvariant())) { $target = $known[$parent.ToLowerInvariant()] } else { $parent = Get-ParentDistinguishedName -DistinguishedName $parent }
    }
    if (-not $target) { return }

    $inventoryById = @{}
    foreach ($gpo in $Inventory) { $inventoryById[([string]$gpo.Id).ToLowerInvariant()] = $gpo }
    $filterById = @{}
    $filterByName = @{}
    foreach ($filter in $WmiFilter) { $filterById[$filter.Id] = $filter; $filterByName[$filter.Name] = $filter }
    $wmiCache = @{}
    $hostName = if ($Principal.DnsHostName) { $Principal.DnsHostName } else { $Principal.Name }
    $disabledStatus = if ($Scope -eq 'Computer') { 'AllSettingsDisabled', 'ComputerSettingsDisabled' } else { 'AllSettingsDisabled', 'UserSettingsDisabled' }

    $precedence = 0
    $rows = @($EffectiveOrder | Where-Object { $_.Target -eq $target } | Sort-Object { [int]$_.Precedence })
    foreach ($row in $rows) {
        $gpo = $inventoryById[([string]$row.GpoId).ToLowerInvariant()]
        $state = 'Applied'
        $reason = 'Linked at {0}' -f $row.LinkedAt
        if ($gpo) {
            $permissions = @(if ($gpo.PSObject.Properties['Permissions']) { $gpo.Permissions })
            $filterName = if ($gpo.PSObject.Properties['WmiFilterName']) { [string]$gpo.WmiFilterName } else { '' }
            $filterId = if ($gpo.PSObject.Properties['WmiFilterId']) { ([string]$gpo.WmiFilterId).ToLowerInvariant() } else { '' }

            if ([string]$gpo.Status -in $disabledStatus) {
                $state = 'NotApplied'
                $reason = 'The {0} configuration of the GPO is disabled' -f $Scope.ToLowerInvariant()
            } elseif ($permissions.Count -gt 0) {
                $security = Test-GPOSecurityFilter -Permission $permissions -Sid $Principal.Sid -Kind $Scope
                if (-not $security.Applies) { $state = 'NotApplied'; $reason = $security.Reason }
                elseif (-not $security.Certain) { $state = 'Conditional'; $reason = '{0}; {1}' -f $reason, $security.Reason }
                else { $reason = '{0}; {1}' -f $reason, $security.Reason }
            } else {
                $state = 'Conditional'
                $reason = 'Security filtering is unknown (no permissions read)'
            }

            if ($state -ne 'NotApplied' -and ($filterName -or $filterId)) {
                $filter = if ($filterId -and $filterById.ContainsKey($filterId)) { $filterById[$filterId] } elseif ($filterName) { $filterByName[$filterName] } else { $null }
                if ($EvaluateWmi -and $filter -and $Scope -eq 'Computer') {
                    if (-not $wmiCache.ContainsKey($filter.Id)) { $wmiCache[$filter.Id] = Test-GPOWmiFilter -Rule @($filter.Rule) -ComputerName $hostName }
                    $wmi = $wmiCache[$filter.Id]
                    if ($wmi.Result -eq $false) { $state = 'NotApplied'; $reason = 'WMI filter "{0}" does not match' -f $filter.Name }
                    elseif ($null -eq $wmi.Result) { $state = 'Conditional'; $reason = 'WMI filter "{0}" could not be evaluated: {1}' -f $filter.Name, $wmi.Error }
                } else {
                    $state = 'Conditional'
                    $reason = 'WMI filter "{0}" was not evaluated' -f $(if ($filter) { $filter.Name } else { $filterName })
                }
            }
        }
        if ($state -ne 'NotApplied') { $precedence++ }
        [pscustomobject]@{
            Principal  = $Principal.Name
            Scope      = $Scope
            Precedence = $(if ($state -eq 'NotApplied') { 0 } else { $precedence })
            GpoId      = [string]$row.GpoId
            GpoName    = [string]$row.GpoName
            LinkedAt   = [string]$row.LinkedAt
            Enforced   = [string]$row.Enforced
            State      = $state
            Reason     = $reason
        }
    }
}

function Get-GPOEditorTrustee {
    <#
    .SYNOPSIS
        Returns the accounts and groups that may edit a GPO and are not part of the standard delegation.
    .DESCRIPTION
        Standard editors (SYSTEM, Administrators, Creator Owner, Enterprise Domain Controllers, Enterprise Admins and,
        for the own domain, Domain Admins and Group Policy Creator Owners) are left out. With -DomainSid every
        trustee is classified: Foreign is $true when its SID belongs to another domain, for example an
        admin domain that was delegated edit rights on purpose. Without -DomainSid nothing is marked as foreign.
        Domain Admins of another domain count as foreign editors, not as standard.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [AllowEmptyCollection()]
        [object[]]$Permission = @(),

        [string]$DomainSid
    )

    $domainPrefix = if ($DomainSid) { $DomainSid.Trim() + '-' } else { $null }
    $gt = Get-GPOText
    foreach ($ace in @($Permission | Where-Object { $_.Sid -and -not $_.Denied -and $_.Permission -in 'GpoEdit', 'GpoEditDeleteModifySecurity' })) {
        $sid = [string]$ace.Sid
        if ($sid -in 'S-1-5-18', 'S-1-5-32-544', 'S-1-3-0', 'S-1-5-9' -or $sid -match '-519$') { continue }
        $foreign = [bool]($domainPrefix -and $sid -match '^S-1-5-21-\d+-\d+-\d+-\d+$' -and -not $sid.StartsWith($domainPrefix, [System.StringComparison]::OrdinalIgnoreCase))
        if (-not $foreign -and $sid -match '-(512|520)$') { continue }
        $name = [string]$ace.Name
        $trusteeDomain = if ($ace.PSObject.Properties['Domain']) { [string]$ace.Domain } else { '' }
        # A trustee whose name could not be resolved (deleted account, trust not reachable) is shown with its SID.
        $identity = if ([string]::IsNullOrWhiteSpace($name) -or $name -match '^S-1-\d') { $gt.UnresolvableSid -f $sid, [char]0x00F6 }
        elseif ($trusteeDomain -and $name -notmatch '[\\@]') { '{0}\{1}' -f $trusteeDomain, $name }
        else { $name }
        [pscustomobject]@{ Identity = $identity; Sid = $sid; Foreign = $foreign; Permission = [string]$ace.Permission }
    }
}

function Get-GPODelegationRow {
    <#
    .SYNOPSIS
        Lists which non-standard accounts and groups may edit how many GPOs.
    .DESCRIPTION
        One row per identity (SID), with the number and names of the GPOs it can edit. An identity that may edit many
        GPOs is marked Widespread (at least 3 GPOs and at least half of all GPOs with known permissions), because
        a delegation to the same identity on many GPOs deserves a review even if it is intended. Origin is
        OtherDomain for identities of another domain (for example an admin domain), OwnDomain otherwise.
    .PARAMETER Inventory
        Output of Get-GPOInventory (with Permissions).
    .PARAMETER DomainSid
        SID of the documented domain; needed to tell identities of other domains apart.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Inventory,

        [string]$DomainSid
    )

    $known = @($Inventory | Where-Object { $_.PSObject.Properties['Permissions'] -and $null -ne $_.Permissions -and @($_.Permissions).Count -gt 0 })
    $byIdentity = @{}
    foreach ($gpo in $known) {
        foreach ($editor in @(Get-GPOEditorTrustee -Permission @($gpo.Permissions) -DomainSid $DomainSid)) {
            if (-not $byIdentity.ContainsKey($editor.Sid)) {
                $byIdentity[$editor.Sid] = [pscustomobject]@{ Editor = $editor; Gpo = [System.Collections.Generic.List[string]]::new() }
            }
            if (-not $byIdentity[$editor.Sid].Gpo.Contains([string]$gpo.DisplayName)) { $byIdentity[$editor.Sid].Gpo.Add([string]$gpo.DisplayName) }
        }
    }
    $rows = foreach ($entry in $byIdentity.Values) {
        $count = $entry.Gpo.Count
        [pscustomobject]@{
            Identity   = $entry.Editor.Identity
            Origin     = if ($entry.Editor.Foreign) { 'OtherDomain' } else { 'OwnDomain' }
            Sid        = $entry.Editor.Sid
            GpoCount   = $count
            GpoTotal   = $known.Count
            Widespread = [bool]($count -ge 3 -and $count * 2 -ge $known.Count)
            Gpos       = (@($entry.Gpo | Sort-Object) -join '; ')
        }
    }
    $rows | Sort-Object @{ Expression = 'GpoCount'; Descending = $true }, Origin, Identity
}

function Get-GPOFinding {
    <#
    .SYNOPSIS
        Returns hygiene findings (HTML text) for one GPO.
    .DESCRIPTION
        Codes: Unlinked, AllLinksDisabled, AllSettingsDisabled, EmptyLinked (linked and active, but without any
        configured setting, so the link has no effect), Empty (no settings, not actively linked), ReportFailed
        (content unknown, never treated as "empty"), VersionMismatch, NoApplyPermission,
        NoAuthenticatedUsersRead (neither Authenticated Users nor Domain Computers can read the GPO, which breaks
        user policy processing since MS16-072), UnknownTrustee (unresolved SID in the ACL), NonAdminEdit (a
        non-administrative account of the own domain may edit the GPO), ForeignDomainEdit (accounts or groups of
        another domain may edit the GPO: often an intended delegation from an admin domain, so it is shown as
        information, not as a warning, and needs -DomainSid), SettingsNotShown (the report shows no setting, but the
        GPO has client-side extensions of a third party such as Citrix, so its content is unknown and the GPO is
        not reported as empty), CpasswordFound (GPP password in SYSVOL, MS14-025),
        Stale (not modified for -StaleAfterDays days), NoComment (only with -RequireComment: no GPO comment).
        Delegation checks use SIDs, so they work on localized systems.
    .PARAMETER DomainSid
        SID of the documented domain. Needed to recognize editors from other domains (ForeignDomainEdit).
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [object]$Gpo,

        [AllowEmptyCollection()]
        [object[]]$LinkRow = @(),

        [AllowNull()]
        [object]$ReportInfo,

        [AllowEmptyCollection()]
        [string[]]$CpasswordFile = @(),

        [ValidateRange(0, 36500)]
        [int]$StaleAfterDays = 0,

        [string]$DomainSid,

        [switch]$RequireComment
    )

    $finding = {
        param([string]$Code, [string]$Text)
        [pscustomobject]@{ Code = $Code; Text = $Text }
    }
    $gt = Get-GPOText

    $activeLink = @($LinkRow | Where-Object { $_.Enabled }).Count -gt 0
    if ($LinkRow.Count -eq 0) {
        & $finding 'Unlinked' $gt.FindUnlinked
    } elseif (-not $activeLink) {
        & $finding 'AllLinksDisabled' $gt.FindAllLinksDisabled
    }
    if ($Gpo.Status -eq 'AllSettingsDisabled') {
        & $finding 'AllSettingsDisabled' $gt.FindAllSettingsDisabled
    }
    if ($ReportInfo) {
        $reportFailed = $ReportInfo.PSObject.Properties['Error'] -and $ReportInfo.Error
        if ($reportFailed) {
            & $finding 'ReportFailed' $gt.FindReportFailed
        } else {
            $noSettings = [bool]$ReportInfo.IsEmpty -or
            ($ReportInfo.PSObject.Properties['Settings'] -and @($ReportInfo.Settings).Count -eq 0)
            $otherExtension = @(if ($Gpo.PSObject.Properties['ExtensionGuid'] -and $Gpo.ExtensionGuid) { $Gpo.ExtensionGuid })
            if ($noSettings -and $otherExtension.Count -gt 0) {
                & $finding 'SettingsNotShown' $gt.FindSettingsNotShown
            } elseif ($noSettings -and $activeLink) {
                & $finding 'EmptyLinked' $gt.FindEmptyLinked
            } elseif ($noSettings) {
                & $finding 'Empty' $gt.FindEmpty
            }
        }
    }
    if (($Gpo.ComputerVersionAD -ne $Gpo.ComputerVersionSysvol) -or ($Gpo.UserVersionAD -ne $Gpo.UserVersionSysvol)) {
        & $finding 'VersionMismatch' $gt.FindVersionMismatch
    }
    if ($null -ne $Gpo.SecurityFiltering -and @($Gpo.SecurityFiltering).Count -eq 0) {
        & $finding 'NoApplyPermission' $gt.FindNoApplyPermission
    }

    $permissions = if ($Gpo.PSObject.Properties['Permissions']) { $Gpo.Permissions } else { $null }
    $permissionList = @(if ($null -ne $permissions) { $permissions })
    $withSid = @($permissionList | Where-Object { $_.Sid })
    if ($null -ne $permissions -and $withSid.Count -gt 0) {
        $readSids = @($withSid | Where-Object {
                -not $_.Denied -and $_.Permission -in 'GpoRead', 'GpoApply', 'GpoEdit', 'GpoEditDeleteModifySecurity' -and
                ($_.Sid -in 'S-1-5-11', 'S-1-1-0' -or $_.Sid -match '-515$')
            })
        if ($readSids.Count -eq 0) {
            & $finding 'NoAuthenticatedUsersRead' $gt.FindNoAuthUsersRead
        }
        $editors = @(Get-GPOEditorTrustee -Permission $withSid -DomainSid $DomainSid)
        $ownEditors = @($editors | Where-Object { -not $_.Foreign })
        $foreignEditors = @($editors | Where-Object { $_.Foreign })
        if ($ownEditors.Count -gt 0) {
            $scopeText = if ($DomainSid) { $gt.FindOwnDomainScope } else { '' }
            & $finding 'NonAdminEdit' ($gt.FindNonAdminEdit -f $scopeText,
                ((@($ownEditors | ForEach-Object { ConvertTo-HtmlText $_.Identity } | Select-Object -Unique)) -join ', '))
        }
        if ($foreignEditors.Count -gt 0) {
            & $finding 'ForeignDomainEdit' ($gt.FindForeignEdit -f
                ((@($foreignEditors | ForEach-Object { ConvertTo-HtmlText $_.Identity } | Select-Object -Unique)) -join ', '))
        }
    }
    $unknown = @($permissionList | Where-Object { -not $_.Name -or $_.Name -match '^S-1-\d' })
    if ($unknown.Count -gt 0) {
        $unknownSid = @($unknown | ForEach-Object { if ($_.Sid) { [string]$_.Sid } else { [string]$_.Name } } | Where-Object { $_ } | Select-Object -Unique)
        & $finding 'UnknownTrustee' ($gt.FindUnknownTrustee -f
            $unknown.Count, (($unknownSid | ForEach-Object { ConvertTo-HtmlText $_ }) -join ', '))
    }
    $cpasswordList = @($CpasswordFile | Where-Object { $_ })
    if ($cpasswordList.Count -gt 0) {
        & $finding 'CpasswordFound' ($gt.FindCpassword -f
            (($cpasswordList | ForEach-Object { ConvertTo-HtmlText $_ }) -join ', '))
    }
    if ($RequireComment -and [string]::IsNullOrWhiteSpace([string]$Gpo.Description)) {
        & $finding 'NoComment' $gt.FindNoComment
    }
    if ($StaleAfterDays -gt 0 -and $Gpo.ModificationTime) {
        $modified = [datetime]$Gpo.ModificationTime
        if ($modified -lt (Get-Date).AddDays(-$StaleAfterDays)) {
            & $finding 'Stale' ($gt.FindStale -f [int]((Get-Date) - $modified).TotalDays, $modified.ToString('yyyy-MM-dd'))
        }
    }
}

#endregion

#region Snapshot and change detection

function New-GPOSnapshot {
    <#
    .SYNOPSIS
        Builds a compact, comparable snapshot of GPOs, links and inheritance flags.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [object[]]$Inventory,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Container,

        [Parameter(Mandatory)]
        [hashtable]$ReportInfoById,

        [string]$Domain
    )

    [pscustomobject]@{
        Generated = (Get-Date).ToString('o')
        Domain    = $Domain
        Gpos      = @(
            foreach ($gpo in $Inventory) {
                $info = $ReportInfoById[$gpo.Id]
                [pscustomobject]@{
                    Id          = $gpo.Id
                    DisplayName = $gpo.DisplayName
                    Status      = $gpo.Status
                    WmiFilter   = $gpo.WmiFilterName
                    VersionAD   = '{0}/{1}' -f $gpo.ComputerVersionAD, $gpo.UserVersionAD
                    Hash        = if ($info) { $info.Hash } else { $null }
                }
            }
        )
        Links     = @(ConvertTo-GPOLinkRow -Container $Container)
        Blocks    = @($Container | ForEach-Object {
                [pscustomobject]@{ Target = $_.DistinguishedName; Blocked = $_.BlockInheritance }
            })
    }
}

function New-GPOChange {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$Type,
        [string]$GpoId,
        [string]$GpoName,
        [string]$Target,
        [string]$Detail,
        [datetime]$Date = (Get-Date)
    )

    [pscustomobject]@{
        Date        = $Date.ToString('yyyy-MM-dd HH:mm')
        Type        = $Type
        GpoId       = $GpoId
        GpoName     = $GpoName
        Target      = $Target
        Detail      = $Detail
        RecordedBy  = if ($script:RecordedBy) { $script:RecordedBy } else { '{0}\{1}' -f $env:USERDOMAIN, $env:USERNAME }
        ChangedAt   = ''
        ChangedOnDc = ''
        ChangedBy   = ''
    }
}

function Compare-GPOSnapshot {
    <#
    .SYNOPSIS
        Detects GPO and link changes between two snapshots and returns change log records.
    .DESCRIPTION
        Without a previous snapshot a single "Initial" record is returned. The editor of a change cannot
        be derived from AD, RecordedBy holds the account that generated the documentation.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [AllowNull()]
        [object]$Previous,

        [Parameter(Mandatory)]
        [object]$Current,

        [datetime]$Date = (Get-Date)
    )

    if (-not $Previous) {
        New-GPOChange -Type Initial -Detail ('{0} GPOs documented' -f @($Current.Gpos).Count) -Date $Date
        return
    }

    $oldGpo = @{}
    foreach ($g in $Previous.Gpos) { $oldGpo[$g.Id] = $g }
    $newGpo = @{}
    foreach ($g in $Current.Gpos) { $newGpo[$g.Id] = $g }

    foreach ($g in $Current.Gpos) {
        $old = $oldGpo[$g.Id]
        if (-not $old) {
            New-GPOChange -Type GpoAdded -GpoId $g.Id -GpoName $g.DisplayName -Date $Date
            continue
        }
        if ($old.DisplayName -ne $g.DisplayName) {
            New-GPOChange -Type GpoRenamed -GpoId $g.Id -GpoName $g.DisplayName `
                -Detail ('{0} -> {1}' -f $old.DisplayName, $g.DisplayName) -Date $Date
        }
        if ($old.Status -ne $g.Status) {
            New-GPOChange -Type StatusChanged -GpoId $g.Id -GpoName $g.DisplayName `
                -Detail ('{0} -> {1}' -f $old.Status, $g.Status) -Date $Date
        }
        if ($old.WmiFilter -ne $g.WmiFilter) {
            New-GPOChange -Type WmiFilterChanged -GpoId $g.Id -GpoName $g.DisplayName `
                -Detail ('{0} -> {1}' -f $old.WmiFilter, $g.WmiFilter) -Date $Date
        }
        if ($old.Hash -and $g.Hash -and $old.Hash -ne $g.Hash) {
            $detail = if ($old.VersionAD -eq $g.VersionAD) {
                'Report content changed, GPO version unchanged ({0}); e.g. after a tool update' -f $g.VersionAD
            } else {
                'Version (Computer/User) {0} -> {1}' -f $old.VersionAD, $g.VersionAD
            }
            New-GPOChange -Type SettingsChanged -GpoId $g.Id -GpoName $g.DisplayName -Detail $detail -Date $Date
        }
    }
    foreach ($g in $Previous.Gpos) {
        if (-not $newGpo[$g.Id]) {
            # A GPO that is gone from the inventory but still linked is usually not readable for the account of this
            # run (for example a read-only account, or the read permission was removed), not deleted.
            $stillLinked = @($Current.Links | Where-Object { $_.GpoId -eq $g.Id }).Count -gt 0
            if ($stillLinked) {
                New-GPOChange -Type GpoNotVisible -GpoId $g.Id -GpoName $g.DisplayName -Date $Date `
                    -Detail 'Not visible to the account of this run (deleted, or no read permission); a link to it still exists'
            } else {
                New-GPOChange -Type GpoRemoved -GpoId $g.Id -GpoName $g.DisplayName -Date $Date
            }
        }
    }

    $oldLink = @{}
    foreach ($l in $Previous.Links) { $oldLink['{0}|{1}' -f $l.GpoId, $l.Target] = $l }
    $newLink = @{}
    foreach ($l in $Current.Links) { $newLink['{0}|{1}' -f $l.GpoId, $l.Target] = $l }

    foreach ($key in $newLink.Keys) {
        $l = $newLink[$key]
        $old = $oldLink[$key]
        if (-not $old) {
            New-GPOChange -Type LinkAdded -GpoId $l.GpoId -GpoName $l.GpoName -Target $l.Target `
                -Detail ('Order {0}, Enforced {1}, Enabled {2}' -f $l.Order, $l.Enforced, $l.Enabled) -Date $Date
            continue
        }
        $diff = @(
            if ($old.Order -ne $l.Order) { 'Order {0} -> {1}' -f $old.Order, $l.Order }
            if ($old.Enforced -ne $l.Enforced) { 'Enforced {0} -> {1}' -f $old.Enforced, $l.Enforced }
            if ($old.Enabled -ne $l.Enabled) { 'Enabled {0} -> {1}' -f $old.Enabled, $l.Enabled }
        )
        if ($diff.Count -gt 0) {
            New-GPOChange -Type LinkChanged -GpoId $l.GpoId -GpoName $l.GpoName -Target $l.Target `
                -Detail ($diff -join '; ') -Date $Date
        }
    }
    foreach ($key in $oldLink.Keys) {
        if (-not $newLink.ContainsKey($key)) {
            $l = $oldLink[$key]
            New-GPOChange -Type LinkRemoved -GpoId $l.GpoId -GpoName $l.GpoName -Target $l.Target -Date $Date
        }
    }

    $oldBlock = @{}
    foreach ($b in $Previous.Blocks) { $oldBlock[$b.Target] = [bool]$b.Blocked }
    foreach ($b in $Current.Blocks) {
        if ($oldBlock.ContainsKey($b.Target) -and $oldBlock[$b.Target] -ne [bool]$b.Blocked) {
            New-GPOChange -Type InheritanceChanged -Target $b.Target `
                -Detail ('Block Inheritance {0} -> {1}' -f $oldBlock[$b.Target], $b.Blocked) -Date $Date
        }
    }
}

#endregion

#region Persistent files (metadata, change log)

function Import-GPOMetadata {
    <#
    .SYNOPSIS
        Reads the manually maintained GPO metadata (purpose, impact, test and approval) keyed by GPO id.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )

    $result = @{}
    if (Test-Path -LiteralPath $Path) {
        foreach ($row in (Import-Csv -LiteralPath $Path -Delimiter ';' -Encoding UTF8)) {
            if ($row.GpoId) { $result[$row.GpoId.ToLowerInvariant()] = $row }
        }
    }
    $result
}

function Update-GPOMetadataFile {
    <#
    .SYNOPSIS
        Adds rows for new GPOs to the metadata CSV and refreshes names. Manual entries are preserved.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string]$Path,

        [Parameter(Mandatory)]
        [object[]]$Inventory
    )

    $existing = Import-GPOMetadata -Path $Path
    $added = 0
    foreach ($gpo in $Inventory) {
        $key = $gpo.Id.ToLowerInvariant()
        if ($existing.ContainsKey($key)) {
            $existing[$key].GpoName = $gpo.DisplayName
            continue
        }
        $row = [ordered]@{}
        foreach ($column in $script:MetadataColumns) { $row[$column] = '' }
        $row.GpoId = $gpo.Id
        $row.GpoName = $gpo.DisplayName
        $existing[$key] = [pscustomobject]$row
        $added++
    }

    if ($PSCmdlet.ShouldProcess($Path, 'Write GPO metadata')) {
        $lines = @(ConvertTo-CsvLine -InputObject @($existing.Values | Sort-Object GpoName |
                    Select-Object -Property $script:MetadataColumns))
        [System.IO.File]::WriteAllLines($Path, $lines, [System.Text.UTF8Encoding]::new($true))
    }
    [pscustomobject]@{ Path = $Path; RowsAdded = $added; RowsTotal = $existing.Count }
}

function Get-GPOChangeOrigin {
    <#
    .SYNOPSIS
        Reads when and on which domain controller an attribute of an AD object was last changed (replication metadata).
    .DESCRIPTION
        Uses Get-ADReplicationAttributeMetadata of ONE domain controller (no event log, no query of all DCs). Returns
        the time of the last originating change and the DC where the change was made, not the account. If the attribute
        was changed several times since the last run, only the last change is visible.
    .PARAMETER DistinguishedName
        Object, for example CN={GUID},CN=Policies,CN=System,DC=corp,DC=local or an OU.
    .PARAMETER Attribute
        LDAP name of the attribute, e.g. versionNumber (GPO content), gPLink (links of a container).
    .PARAMETER Server
        Domain controller to ask.
    .PARAMETER Credential
        Alternate credential for the AD call.
    .OUTPUTS
        System.Management.Automation.PSCustomObject with ChangedAt (datetime) and ChangedOnDc; nothing if no metadata exists.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$DistinguishedName,
        [Parameter(Mandatory)][string]$Attribute,
        [Parameter(Mandatory)][string]$Server,
        [pscredential]$Credential
    )

    $adCredential = @{}
    if ($Credential) { $adCredential.Credential = $Credential }
    $metadata = @(Get-ADReplicationAttributeMetadata -Object $DistinguishedName -Server $Server -Properties $Attribute @adCredential -ErrorAction Stop |
            Where-Object { $_.AttributeName -eq $Attribute }) | Select-Object -First 1
    if (-not $metadata -or -not $metadata.LastOriginatingChangeTime) { return }
    $dc = $null
    if ("$($metadata.LastOriginatingChangeDirectoryServerIdentity)" -match 'CN=NTDS Settings,CN=([^,]+),') { $dc = $Matches[1] }
    [pscustomobject]@{ ChangedAt = [datetime]$metadata.LastOriginatingChangeTime; ChangedOnDc = $dc }
}

function Get-GPOChangeActor {
    <#
    .SYNOPSIS
        Finds the account that changed an AD object in the Security log of ONE domain controller (event 5136).
    .DESCRIPTION
        Event 5136 (directory service object modified) is only written on the DC where the change was made and only
        if "Audit Directory Service Changes" is enabled and the object has a matching audit entry (SACL). The query is
        limited to a short time window around the known change time, so it is cheap. The result says why nothing was
        found instead of guessing.
    .PARAMETER ObjectDn
        Distinguished name of the changed object.
    .PARAMETER Attribute
        LDAP name of the changed attribute.
    .PARAMETER ComputerName
        FQDN of the domain controller where the change originated.
    .PARAMETER Time
        Time of the change (from the replication metadata).
    .PARAMETER Credential
        Alternate credential for the remote event log access.
    .PARAMETER WindowSeconds
        Seconds before and after Time that are searched.
    .OUTPUTS
        System.Management.Automation.PSCustomObject with Actor (DOMAIN\user) and Reason.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$ObjectDn,
        [Parameter(Mandatory)][string]$Attribute,
        [Parameter(Mandatory)][string]$ComputerName,
        [Parameter(Mandatory)][datetime]$Time,
        [pscredential]$Credential,
        [ValidateRange(1, 3600)][int]$WindowSeconds = 120
    )

    $format = "yyyy-MM-dd'T'HH:mm:ss.000'Z'"
    $utc = $Time.ToUniversalTime()
    $from = $utc.AddSeconds(-$WindowSeconds).ToString($format, [cultureinfo]::InvariantCulture)
    $to = $utc.AddSeconds($WindowSeconds).ToString($format, [cultureinfo]::InvariantCulture)
    # Only the event id and the time are filtered in the query; names are compared case-insensitively afterwards.
    $query = @{
        LogName      = 'Security'
        ComputerName = $ComputerName
        FilterXPath  = "*[System[(EventID=5136) and TimeCreated[@SystemTime>='$from' and @SystemTime<='$to']]]"
        MaxEvents    = 500
    }
    if ($Credential) { $query.Credential = $Credential }
    try {
        $events = @(Get-WinEvent @query -ErrorAction Stop)
    } catch {
        if ($_.FullyQualifiedErrorId -like 'NoMatchingEventsFound*') {
            return [pscustomobject]@{ Actor = $null; Reason = 'no event 5136 in the time window (auditing of directory service changes off, or log rotated)' }
        }
        return [pscustomobject]@{ Actor = $null; Reason = "event log of $ComputerName not readable: $($_.Exception.Message)" }
    }
    foreach ($event in $events) {
        $data = @{}
        foreach ($node in ([xml]$event.ToXml()).Event.EventData.Data) { $data[$node.Name] = $node.'#text' }
        if ($data['ObjectDN'] -ieq $ObjectDn -and $data['AttributeLDAPDisplayName'] -ieq $Attribute -and $data['SubjectUserName']) {
            $actor = if ($data['SubjectDomainName']) { '{0}\{1}' -f $data['SubjectDomainName'], $data['SubjectUserName'] } else { $data['SubjectUserName'] }
            return [pscustomobject]@{ Actor = $actor; Reason = $null }
        }
    }
    [pscustomobject]@{ Actor = $null; Reason = "no event 5136 for this object and attribute among $($events.Count) event(s) in the time window" }
}

function Add-GPOChangeOrigin {
    <#
    .SYNOPSIS
        Adds time and domain controller (and optionally the account) of each change to the change log records.
    .DESCRIPTION
        For every changed GPO or container one replication metadata query is made against the given DC (results are
        cached per object and attribute), so the cost depends on the number of changes, not on the number of GPOs.
        With -ResolveChangedBy the Security log of the originating DC is searched for event 5136 in a short time window.
        Failures never stop the documentation: the fields stay empty and one warning summarizes the problem.
    .PARAMETER Change
        Records from Compare-GPOSnapshot.
    .PARAMETER Domain
        DNS name of the domain (used to build the GPO object names and the FQDN of the originating DC).
    .PARAMETER Server
        Domain controller used for the replication metadata queries.
    .PARAMETER ResolveChangedBy
        Also search event 5136 on the originating DC.
    .PARAMETER MaxLookup
        Maximum number of metadata queries per run.
    .OUTPUTS
        System.Management.Automation.PSCustomObject
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [AllowEmptyCollection()][object[]]$Change = @(),
        [Parameter(Mandatory)][string]$Domain,
        [Parameter(Mandatory)][string]$Server,
        [pscredential]$Credential,
        [switch]$ResolveChangedBy,
        [ValidateRange(1, 5000)][int]$MaxLookup = 500
    )

    $attributeByType = @{
        GpoAdded = 'displayName'; GpoRenamed = 'displayName'; StatusChanged = 'flags'; WmiFilterChanged = 'gPCWQLFilter'
        SettingsChanged = 'versionNumber'; LinkAdded = 'gPLink'; LinkChanged = 'gPLink'; LinkRemoved = 'gPLink'
        InheritanceChanged = 'gPOptions'
    }
    $gpoTypes = 'GpoAdded', 'GpoRenamed', 'StatusChanged', 'WmiFilterChanged', 'SettingsChanged'
    $domainDn = 'DC=' + ($Domain.Trim() -split '\.' -join ',DC=')
    $originCache = @{}
    $actorCache = @{}
    $lookups = 0
    $failures = [System.Collections.Generic.List[string]]::new()

    foreach ($record in $Change) {
        $attribute = $attributeByType[[string]$record.Type]
        if (-not $attribute) { $record; continue }
        $objectDn = if ($gpoTypes -contains $record.Type) {
            'CN={{{0}}},CN=Policies,CN=System,{1}' -f ([string]$record.GpoId).Trim('{', '}').ToUpperInvariant(), $domainDn
        } else {
            [string]$record.Target
        }
        if (-not $objectDn) { $record; continue }

        $key = '{0}|{1}' -f $objectDn.ToLowerInvariant(), $attribute
        if (-not $originCache.ContainsKey($key)) {
            $originCache[$key] = $null
            if ($lookups -lt $MaxLookup) {
                $lookups++
                try {
                    $originCache[$key] = Get-GPOChangeOrigin -DistinguishedName $objectDn -Attribute $attribute -Server $Server -Credential $Credential
                } catch {
                    $failures.Add("$objectDn ($attribute): $($_.Exception.Message)")
                }
            } elseif ($lookups -eq $MaxLookup) {
                $lookups++
                $failures.Add("limit of $MaxLookup lookups reached, further changes have no origin")
            }
        }
        $origin = $originCache[$key]
        if ($origin) {
            $record.ChangedAt = $origin.ChangedAt.ToString('yyyy-MM-dd HH:mm')
            $record.ChangedOnDc = $origin.ChangedOnDc
            if ($ResolveChangedBy) {
                if (-not $origin.ChangedOnDc) {
                    $record.ChangedBy = (Get-GPOText).ChangedByUnknownDc
                } else {
                    if (-not $actorCache.ContainsKey($key)) {
                        $actorCache[$key] = Get-GPOChangeActor -ObjectDn $objectDn -Attribute $attribute -Time $origin.ChangedAt `
                            -ComputerName ('{0}.{1}' -f $origin.ChangedOnDc, $Domain.Trim()) -Credential $Credential
                        if ($actorCache[$key].Reason) { $failures.Add("$($origin.ChangedOnDc): $($actorCache[$key].Reason)") }
                    }
                    $record.ChangedBy = if ($actorCache[$key].Actor) { $actorCache[$key].Actor } else { (Get-GPOText).ChangedByUnknown -f $actorCache[$key].Reason }
                }
            }
        }
        $record
    }
    if ($failures.Count -gt 0) {
        $unique = @($failures | Select-Object -Unique)
        Write-Warning ("Change origin: {0} problem(s), the affected change log entries have no time/DC/account. First: {1}" -f $unique.Count, $unique[0])
    }
}

function Add-GPOChangeLog {
    <#
    .SYNOPSIS
        Appends change records to the persistent ChangeLog.csv and returns the complete log.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string]$Path,

        [AllowEmptyCollection()]
        [object[]]$Change = @()
    )

    $log = @(Get-GPOChangeLog -Path $Path)
    if ($Change.Count -gt 0) {
        $log += $Change
        if ($PSCmdlet.ShouldProcess($Path, 'Append change log')) {
            $lines = @(ConvertTo-CsvLine -InputObject @($log | Select-Object Date, Type, GpoId, GpoName, Target, Detail, RecordedBy, ChangedAt, ChangedOnDc, ChangedBy))
            try {
                [System.IO.File]::WriteAllLines($Path, $lines, [System.Text.UTF8Encoding]::new($true))
            } catch {
                $account = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
                $reason = if ($_.Exception.InnerException) { $_.Exception.InnerException.Message } else { $_.Exception.Message }
                $state = 'the file does not exist'
                if (Test-Path -LiteralPath $Path -PathType Container) { $state = 'the path is a FOLDER, not a file' }
                elseif (Test-Path -LiteralPath $Path) {
                    $item = Get-Item -LiteralPath $Path -Force
                    $owner = try { (Get-Acl -LiteralPath $Path).Owner } catch { 'unknown' }
                    $state = 'attributes: {0}, owner: {1}, size: {2} bytes' -f $item.Attributes, $owner, $item.Length
                }
                throw ("The change log '{0}' cannot be written as {1}: {2} ({3}). Possible causes: owned by another account or without write access for {1}, read-only, open in another program, " +
                    "or blocked by a virus scanner or endpoint protection. Fix the access, or rename the file (the history of the change log is then lost), or choose another -OutputPath.") -f $Path, $account, $reason, $state
            }
        }
    }
    $log
}

function Get-GPOChangeLog {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )

    if (Test-Path -LiteralPath $Path) {
        Import-Csv -LiteralPath $Path -Delimiter ';' -Encoding UTF8
    }
}

function Save-GPOSnapshot {
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [object]$Snapshot,

        [Parameter(Mandatory)]
        [string]$StatePath
    )

    $null = New-Item -ItemType Directory -Path $StatePath -Force
    $file = Join-Path $StatePath ('snapshot-{0}.json' -f (Get-Date -Format 'yyyyMMdd-HHmmss'))
    if ($PSCmdlet.ShouldProcess($file, 'Save snapshot')) {
        Write-Utf8File -Path $file -Content ($Snapshot | ConvertTo-Json -Depth 6)
        $file
    }
}

function Get-LatestGPOSnapshot {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string]$StatePath
    )

    if (-not (Test-Path -LiteralPath $StatePath)) { return }
    $latest = Get-ChildItem -LiteralPath $StatePath -Filter 'snapshot-*.json' |
        Sort-Object Name | Select-Object -Last 1
    if ($latest) {
        Get-Content -LiteralPath $latest.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
    }
}

#endregion

#region HTML rendering

function Format-ChangeRow {
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory)]
        [object]$Change,

        [switch]$IncludeGpo
    )

    $label = (Get-GPOText).ChangeType[[string]$Change.Type]
    if (-not $label) { $label = ConvertTo-HtmlText $Change.Type }
    $cells = @((ConvertTo-HtmlText $Change.Date), $label)
    if ($IncludeGpo) { $cells += ConvertTo-HtmlText $Change.GpoName }
    $cells += (ConvertTo-HtmlText $(if ($Change.Target) { "$($Change.Target) $($Change.Detail)" } else { $Change.Detail }))
    $cells += (ConvertTo-HtmlText $Change.RecordedBy)
    $origin = @(foreach ($name in 'ChangedAt', 'ChangedOnDc', 'ChangedBy') {
            if ($Change.PSObject.Properties[$name] -and $Change.$name) { $Change.$name }
        }) -join ' / '
    $cells += (ConvertTo-HtmlText $origin)
    , $cells
}

function New-GPODocumentPage {
    <#
    .SYNOPSIS
        Renders the documentation page of one GPO following the documentation template.
    .OUTPUTS
        System.String (HTML)
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [object]$Gpo,

        [Parameter(Mandatory)]
        [string]$DomainName,

        [AllowEmptyCollection()]
        [object[]]$LinkRow = @(),

        [AllowNull()]
        [object]$ReportInfo,

        [AllowNull()]
        [object]$Metadata,

        [AllowNull()]
        [object]$Backup,

        [AllowEmptyCollection()]
        [object[]]$ChangeLog = @(),

        [string]$ReportRelativePath,

        [AllowEmptyCollection()]
        [object[]]$Finding,

        [string]$CustomerName
    )

    $e = { param($v) ConvertTo-HtmlText $v }
    $gt = Get-GPOText
    $manual = {
        param($name)
        $value = if ($Metadata -and $Metadata.PSObject.Properties[$name]) { $Metadata.$name } else { $null }
        if ([string]::IsNullOrWhiteSpace($value)) {
            '<span class="todo">{0}</span>' -f ($gt.NotMaintained -f $name)
        } else {
            & $e $value
        }
    }

    $sb = [System.Text.StringBuilder]::new()
    [void]$sb.AppendLine('<p><a href="../index.html">' + $gt.BackToIndex + '</a></p>')
    $customerSuffix = if ($CustomerName) { ' ({0})' -f (& $e $CustomerName) } else { '' }
    [void]$sb.AppendLine("<h1>$($gt.GpoDocTitle)$(& $e $Gpo.DisplayName)$customerSuffix</h1>")

    $pageFindings = if ($PSBoundParameters.ContainsKey('Finding')) { @($Finding) } else { @(Get-GPOFinding -Gpo $Gpo -LinkRow $LinkRow -ReportInfo $ReportInfo) }
    foreach ($f in $pageFindings) {
        [void]$sb.AppendLine("<div class=""finding"">$($f.Text)</div>")
    }

    $description = if ($Gpo.Description) { (& $e $Gpo.Description) -replace '\r?\n', '<br>' } else { '<span class="muted">' + $gt.NoCommentMaintained + '</span>' }
    $general = [ordered]@{
        $gt.LblGpoName        = & $e $Gpo.DisplayName
        $gt.LblGpoId          = & $e $Gpo.Id
        $gt.LblComment        = $description
        $gt.LblStatus         = & $e $(if ($gt.GpoStatus[[string]$Gpo.Status]) { $gt.GpoStatus[[string]$Gpo.Status] } else { $Gpo.Status })
        $gt.LblCreated        = & $e $Gpo.CreationTime
        $gt.LblCreatedBy      = & $e $Gpo.Owner
        $gt.LblModified       = & $e $Gpo.ModificationTime
        $gt.LblResponsible    = & $manual 'Verantwortlicher'
        $gt.LblVersionAd      = & $e ('{0} / {1}' -f $Gpo.ComputerVersionAD, $Gpo.UserVersionAD)
        $gt.LblVersionSysvol  = & $e ('{0} / {1}' -f $Gpo.ComputerVersionSysvol, $Gpo.UserVersionSysvol)
    }
    [void]$sb.AppendLine('<h2>' + $gt.H2General + '</h2>')
    [void]$sb.AppendLine((ConvertTo-HtmlKeyValueTable -Data $general))

    [void]$sb.AppendLine('<h2>' + $gt.H2Link + '</h2>')
    $rows = [System.Collections.Generic.List[object]]::new()
    foreach ($l in ($LinkRow | Sort-Object Scope, Target)) {
        $rows.Add(@(
                (& $e $l.Scope), (& $e $l.Target), (& $e $l.Order),
                $(if ($l.Enabled) { $gt.Yes } else { '<span class="badge warn">' + $gt.No + '</span>' }),
                $(if ($l.Enforced) { '<span class="badge">' + $gt.Yes + '</span>' } else { $gt.No }),
                $(if ($l.InheritanceBlocked) { $gt.Yes } else { $gt.No })
            ))
    }
    [void]$sb.AppendLine((ConvertTo-HtmlTable `
                -Header $gt.ColType, $gt.ColLinkedTo, $gt.ColLinkOrder, $gt.ColEnabled, $gt.ColEnforced, $gt.ColInheritanceBlocked `
                -Row $rows -EmptyText $gt.NotLinked))
    $wmi = if ($Gpo.WmiFilterName) { & $e $Gpo.WmiFilterName } else { $gt.WmiNone }
    $security = if ($null -eq $Gpo.SecurityFiltering) {
        '<span class="todo">' + $gt.NotReadable + '</span>'
    } elseif (@($Gpo.SecurityFiltering).Count -eq 0) {
        '<span class="badge warn">' + $gt.FilterNone + '</span>'
    } else {
        (@($Gpo.SecurityFiltering) | ForEach-Object { & $e $_ }) -join '<br>'
    }
    $linkedOu = @($LinkRow | Where-Object { $_.Scope -eq 'OU' } | ForEach-Object { & $e $_.Target }) -join '<br>'
    if (-not $linkedOu) { $linkedOu = '<span class="muted">-</span>' }
    $yesNo = { param($flag) if ($flag) { $gt.Yes } else { $gt.No } }
    [void]$sb.AppendLine((ConvertTo-HtmlKeyValueTable -Data ([ordered]@{
                    $gt.LblLinkedOus = $linkedOu
                    $gt.LblLinkedDomain = & $e $DomainName
                    $gt.LblSecurityFiltering = $security
                    $gt.LblWmiFilter = $wmi
                    $gt.LblEnforcement = & $yesNo (@($LinkRow | Where-Object { $_.Enforced }).Count -gt 0)
                    $gt.LblInheritanceBlocked = & $yesNo (@($LinkRow | Where-Object { $_.InheritanceBlocked }).Count -gt 0)
                })))

    [void]$sb.AppendLine('<h2>' + $gt.H2Config + '</h2>')
    if ($ReportInfo -and -not $ReportInfo.Error) {
        [void]$sb.AppendLine('<p class="toolbar">' + $gt.SearchSettings + '<input type="search" id="settingfilter" placeholder="' + $gt.SearchSettingsPlaceholder + '" oninput="settingSearch(this.value)"> <span class="muted small" id="settingcount"></span></p>')
        [void]$sb.AppendLine('<script>function settingSearch(q){q=q.toLowerCase();var ds=document.querySelectorAll("details.cat"),total=0;' +
            'for(var i=0;i<ds.length;i++){var d=ds[i],rows=d.querySelectorAll("tr"),hit=0;' +
            'for(var j=0;j<rows.length;j++){var r=rows[j];if(r.querySelector("th")){continue;}' +
            'var m=q===""||r.textContent.toLowerCase().indexOf(q)>=0;r.style.display=m?"":"none";if(m){hit++;}}' +
            'd.style.display=(q===""||hit>0)?"":"none";if(q!==""&&hit>0){d.open=true;}total+=hit;}' +
            'document.getElementById("settingcount").textContent=q===""?"":total+"' + $gt.JsHits + '";}</script>')
        $settings = @($ReportInfo.Settings)
        foreach ($scope in $script:TemplateCategory.Keys) {
            $enabled = if ($scope -eq 'Computer') { $ReportInfo.ComputerEnabled } else { $ReportInfo.UserEnabled }
            $badge = if ($enabled) { '<span class="badge ok">' + $gt.BadgeEnabled + '</span>' } else { '<span class="badge warn">' + $gt.BadgeDisabled + '</span>' }
            $scopeLabel = if ($scope -eq 'Computer') { $gt.ScopeComputer } else { $gt.ScopeUser }
            [void]$sb.AppendLine("<h3>$scopeLabel $badge</h3><p class=""muted"">$($gt.Policies)</p>")

            $scopeRows = @($settings | Where-Object { $_.Scope -eq $scope })
            $categories = @($script:TemplateCategory[$scope]) +
            @($scopeRows | Where-Object { $script:TemplateCategory[$scope] -notcontains $_.Category } |
                    Select-Object -ExpandProperty Category -Unique)
            foreach ($category in $categories) {
                $categoryRows = @($scopeRows | Where-Object { $_.Category -eq $category } | Sort-Object Setting)
                $categoryLabel = if ($gt.Category.ContainsKey([string]$category)) { $gt.Category[[string]$category] } else { $category }
                $withComment = @($categoryRows | Where-Object { $_.PSObject.Properties['Comment'] -and $_.Comment }).Count
                $tableRows = [System.Collections.Generic.List[object]]::new()
                if ($category -eq 'Registry-Werte' -and $categoryRows.Count -gt 0) {
                    foreach ($s in $categoryRows) {
                        $valueName = if ($s.RegValueName) { $s.RegValueName } else { '(Default)' }
                        $tableRows.Add(@((& $e $s.RegHive), (& $e $s.RegKey), (& $e $valueName), (& $e $s.RegType), (& $e $s.RegData)))
                    }
                    [void]$sb.AppendLine("<details class=""cat""><summary>$(& $e $categoryLabel) <span class=""badge"">$($categoryRows.Count)</span></summary>")
                    [void]$sb.AppendLine('<p class="muted">' + $gt.RegistryNote + '</p>')
                    [void]$sb.AppendLine((ConvertTo-HtmlTable -Header $gt.ColHive, $gt.ColKey, $gt.ColValueName, $gt.ColTypeAction, $gt.ColData -Row $tableRows))
                    [void]$sb.AppendLine('</details>')
                    continue
                }
                foreach ($s in $categoryRows) {
                    $lines = if ($s.PSObject.Properties['Lines']) { @($s.Lines) } else { @(([string]$s.Value) -split '; ') }
                    $detail = @(ConvertTo-GPOSettingDetail -Line $lines)
                    $valueHtml = if ($detail.Count -gt 0) {
                        (@($detail | ForEach-Object {
                                    if ($_.Key) { '<div><span class="muted">{0}:</span> {1}</div>' -f (& $e $_.Key), (& $e $_.Value) }
                                    else { '<div>{0}</div>' -f (& $e $_.Value) }
                                })) -join ''
                    } else {
                        & $e $s.Value
                    }
                    $cells = @((& $e $s.Setting), $valueHtml)
                    if ($withComment) { $cells += (& $e $(if ($s.PSObject.Properties['Comment']) { $s.Comment } else { '' })) }
                    $tableRows.Add($cells)
                }
                $header = if ($withComment) { $gt.ColSetting, $gt.ColValue, $gt.ColComment } else { $gt.ColSetting, $gt.ColValue }
                [void]$sb.AppendLine("<details class=""cat""><summary>$(& $e $categoryLabel) <span class=""badge"">$($categoryRows.Count)</span></summary>")
                [void]$sb.AppendLine((ConvertTo-HtmlTable -Header $header -Row $tableRows -EmptyText $gt.NotConfigured))
                [void]$sb.AppendLine('</details>')
            }
        }
        if ($ReportRelativePath) {
            [void]$sb.AppendLine("<p>$($gt.AllSettingsDetail)<a href=""$(& $e $ReportRelativePath)"">$($gt.NativeReport)</a></p>")
        }
    } else {
        $reason = if ($ReportInfo) { & $e $ReportInfo.Error } else { $gt.NoReport }
        [void]$sb.AppendLine("<p class=""finding"">$($gt.ReportFailedPrefix)$reason</p>")
    }

    [void]$sb.AppendLine('<h2>' + $gt.H2Purpose + '</h2>')
    $purpose = if ($Metadata -and -not [string]::IsNullOrWhiteSpace($Metadata.Zweck)) {
        & $e $Metadata.Zweck
    } elseif ($Gpo.Description) {
        (& $e $Gpo.Description) + ' <span class="muted">' + $gt.FromAdDescription + '</span>'
    } else {
        & $manual 'Zweck'
    }
    [void]$sb.AppendLine((ConvertTo-HtmlKeyValueTable -Data ([ordered]@{
                    $gt.LblPurpose = $purpose
                    $gt.LblAffectedSystems = & $manual 'BetroffeneSysteme'
                })))

    [void]$sb.AppendLine('<h2>' + $gt.H2Impact + '</h2>')
    $targets = @($LinkRow | Where-Object { $_.Enabled } | ForEach-Object { & $e $_.Target }) -join '<br>'
    if (-not $targets) { $targets = '<span class="muted">-</span>' }
    [void]$sb.AppendLine((ConvertTo-HtmlKeyValueTable -Data ([ordered]@{
                    $gt.LblAffectedLinkTargets = $targets
                    $gt.LblAffectedUserGroups = & $manual 'BetroffeneBenutzergruppen'
                    $gt.LblAffectedComputers = & $manual 'BetroffeneComputer'
                    $gt.LblSideEffects = & $manual 'Nebenwirkungen'
                    $gt.LblDependencies = & $manual 'Abhaengigkeiten'
                })))

    [void]$sb.AppendLine('<h2>' + $gt.H2Test + '</h2>')
    [void]$sb.AppendLine((ConvertTo-HtmlKeyValueTable -Data ([ordered]@{
                    $gt.LblTestEnv = & $manual 'Testumgebung'
                    $gt.LblTestDate = & $manual 'Testdatum'
                    $gt.LblTester = & $manual 'Tester'
                    $gt.LblApprovedBy = & $manual 'FreigabeDurch'
                })))

    [void]$sb.AppendLine('<h2>' + $gt.H2Changes + '</h2>')
    $changeRows = [System.Collections.Generic.List[object]]::new()
    foreach ($c in ($ChangeLog | Where-Object { $_.GpoId -eq $Gpo.Id } | Sort-Object Date -Descending)) {
        $changeRows.Add((Format-ChangeRow -Change $c))
    }
    [void]$sb.AppendLine((ConvertTo-HtmlTable -Header $gt.ColDate, $gt.ColChange, $gt.ColDetails, $gt.ColRecordedBy, $gt.ColChangedPerAd `
                -Row $changeRows -EmptyText $gt.NoChanges))

    [void]$sb.AppendLine('<h2>' + $gt.H2Rollback + '</h2>')
    $backupText = if ($Backup) { $gt.Yes } else { '<span class="badge warn">' + $gt.No + '</span>' }
    $backupPath = if ($Backup) { & $e $Backup.BackupDirectory } else { '-' }
    $backupId = if ($Backup) { & $e $Backup.BackupId } else { '-' }
    [void]$sb.AppendLine((ConvertTo-HtmlKeyValueTable -Data ([ordered]@{
                    $gt.LblBackup = $backupText
                    $gt.LblBackupPath = $backupPath
                    $gt.LblBackupId = $backupId
                    $gt.LblNote = & $manual 'RollbackHinweis'
                })))
    $steps = [System.Collections.Generic.List[string]]::new()
    $steps.Add("# $($gt.RollbackDisable)`n(Get-GPO -Guid '$($Gpo.Id)').GpoStatus = 'AllSettingsDisabled'")
    foreach ($l in ($LinkRow | Where-Object { $_.Scope -ne 'Site' })) {
        $steps.Add("# $($gt.RollbackRemoveLink)`nRemove-GPLink -Guid '$($Gpo.Id)' -Target '$($l.Target)'")
    }
    if ($Backup) {
        $steps.Add("# $($gt.RollbackRestore)`nRestore-GPO -Guid '$($Gpo.Id)' -BackupId '$($Backup.BackupId)' -Path '$($Backup.BackupDirectory)'")
    }
    [void]$sb.AppendLine('<p>' + $gt.RollbackSteps + '</p>')
    [void]$sb.AppendLine("<pre>$(($steps -join "`n`n") | ConvertTo-HtmlText)</pre>")

    ConvertTo-HtmlPage -Title "GPO: $($Gpo.DisplayName)" -Body $sb.ToString()
}

function New-GPOIndexPage {
    <#
    .SYNOPSIS
        Renders the overview page: inventory, link order per OU, effective precedence and change log.
    .OUTPUTS
        System.String (HTML)
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [string]$DomainName,

        [Parameter(Mandatory)]
        [object[]]$Inventory,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Container,

        [AllowEmptyCollection()]
        [object[]]$EffectiveOrder = @(),

        [AllowEmptyCollection()]
        [object[]]$ChangeLog = @(),

        [Parameter(Mandatory)]
        [hashtable]$PageById,

        [Parameter(Mandatory)]
        [hashtable]$FindingCountById,

        [AllowEmptyCollection()]
        [object[]]$Finding = @(),

        [string]$BackupRelativePath,
        [string]$BenchmarkSummary,
        [System.Collections.Specialized.OrderedDictionary]$RunInfo,

        [AllowEmptyCollection()]
        [object[]]$Conflict = @(),

        [AllowEmptyCollection()]
        [object[]]$Delegation = @(),

        [string]$CustomerName,
        [switch]$NoNativeReport,
        [int]$MaxChangeRows = 200
    )

    $e = { param($v) ConvertTo-HtmlText $v }
    $gt = Get-GPOText
    $linkedIds = @{}
    foreach ($c in $Container) { foreach ($l in $c.Links) { $linkedIds[$l.GpoId] = $true } }
    $unlinked = @($Inventory | Where-Object { -not $linkedIds.ContainsKey($_.Id) }).Count
    $disabled = @($Inventory | Where-Object { $_.Status -eq 'AllSettingsDisabled' }).Count
    $withFindings = @($FindingCountById.Values | Where-Object { $_ -gt 0 }).Count

    $sb = [System.Text.StringBuilder]::new()
    $customerSuffix = if ($CustomerName) { ' ({0})' -f (& $e $CustomerName) } else { '' }
    [void]$sb.AppendLine("<h1>$($gt.GpoDocTitle)$(& $e $DomainName)$customerSuffix</h1>")
    [void]$sb.AppendLine("<p class=""muted"">$($gt.CreatedOn)$(& $e (Get-Date -Format $gt.DateFormat))</p>")
    if ($RunInfo) {
        [void]$sb.AppendLine('<h2>' + $gt.H2Scope + '</h2>')
        [void]$sb.AppendLine((ConvertTo-HtmlKeyValueTable -Data $RunInfo))
    } else {
        [void]$sb.AppendLine("<p class=""muted"">$($gt.CreatedByUser)$(& $e $env:USERNAME)</p>")
    }
    [void]$sb.AppendLine((('<div class="cards"><span><b>{0}</b>' + $gt.CardGpos + '</span><span><b>{1}</b>' + $gt.CardUnlinked + '</span>' +
            '<span><b>{2}</b>' + $gt.CardDisabled + '</span><span{5}><b>{3}</b>' + $gt.CardFindings + '</span>' +
            '<span><b>{4}</b>' + $gt.CardTargets + '</span></div>') -f
        $Inventory.Count, $unlinked, $disabled, $withFindings, @($Container | Where-Object { $_.Links.Count }).Count, $(if ($withFindings -gt 0) { ' class="warn"' } else { '' })))
    [void]$sb.AppendLine('<p class="links">' + $(if ($NoNativeReport) { '' } else { '<a href="AllGPOs.html">' + $gt.NativeAll + '</a>' }) +
        '<a href="Inventory.csv">Inventory.csv</a><a href="Links.csv">Links.csv</a>' +
        '<a href="Settings.csv">Settings.csv</a><a href="Findings.csv">Findings.csv</a>' +
        '<a href="Conflicts.csv">Conflicts.csv</a><a href="Delegations.csv">Delegations.csv</a><a href="Summary.json">Summary.json</a>' +
        '<a href="EffectivePolicy.csv">EffectivePolicy.csv</a>' +
        $(if ($BackupRelativePath) { "<span class=""chip"">Backup: $(& $e $BackupRelativePath)</span>" } else { '' }) +
        $(if ($BenchmarkSummary) { '<a href="SecurityBenchmark.html"><b>Security Benchmark</b></a> <span class="muted small">' + (& $e $BenchmarkSummary) + '</span>' } else { '' }) + '</p>')
    [void]$sb.AppendLine('<p class="toolbar">' + $gt.FilterLabel + '<input type="search" id="gpofilter" placeholder="' + $gt.FilterPlaceholder + '" oninput="gpoFilter(this.value)"></p>')
    [void]$sb.AppendLine('<script>function gpoFilter(q){q=q.toLowerCase();var rows=document.querySelectorAll("#inventory tr,#findings tr,#conflicts tr,#delegations tr");' +
        'for(var i=0;i<rows.length;i++){if(rows[i].querySelector("th")){continue;}' +
        'rows[i].style.display=rows[i].textContent.toLowerCase().indexOf(q)<0?"none":"";}}</script>')

    [void]$sb.AppendLine('<h2>' + $gt.H2Inventory + '</h2>')
    $linkCount = @{}
    foreach ($c in $Container) { foreach ($l in $c.Links) { $linkCount[$l.GpoId] = 1 + [int]$linkCount[$l.GpoId] } }
    $rows = [System.Collections.Generic.List[object]]::new()
    foreach ($gpo in ($Inventory | Sort-Object DisplayName)) {
        $name = & $e $gpo.DisplayName
        if ($PageById.ContainsKey($gpo.Id)) { $name = "<a href=""$(& $e $PageById[$gpo.Id])"">$name</a>" }
        $findings = [int]$FindingCountById[$gpo.Id]
        $comment = if ($gpo.PSObject.Properties['Description']) { [string]$gpo.Description } else { '' }
        $commentCell = if ($comment) { '<span title="{0}">{1}</span>' -f ((& $e $comment) -replace '"', '&quot;'), (& $e (Limit-Text -Text $comment -Length 80)) } else { '' }
        $rows.Add(@(
                $name, $commentCell, (& $e $gpo.Status), [int]$linkCount[$gpo.Id], (& $e $gpo.WmiFilterName),
                (& $e $gpo.Owner), (& $e $gpo.ModificationTime),
                $(if ($findings) { "<span class=""badge warn"">$findings</span>" } else { '' })
            ))
    }
    [void]$sb.AppendLine('<div id="inventory">')
    [void]$sb.AppendLine((ConvertTo-HtmlTable -Header $gt.ColGpo, $gt.ColComment, $gt.ColStatus, $gt.ColLinks, $gt.LblWmiFilter, $gt.ColOwner, $gt.ColModifiedShort, $gt.ColFindings -Row $rows))
    [void]$sb.AppendLine('</div>')

    if ($Finding.Count) {
        [void]$sb.AppendLine('<h2>' + $gt.H2Findings + '</h2>')
        $findingRows = [System.Collections.Generic.List[object]]::new()
        $codeOrder = @{
            CpasswordFound = 0; NoAuthenticatedUsersRead = 1; EmptyLinked = 2; ReportFailed = 3; NonAdminEdit = 4
            AllSettingsDisabled = 5; UnknownTrustee = 6; NoApplyPermission = 7; VersionMismatch = 8; ForeignDomainEdit = 9
        }
        $sortedFindings = $Finding | Sort-Object { if ($codeOrder.ContainsKey($_.Code)) { $codeOrder[$_.Code] } else { 20 } }, GpoName
        foreach ($f in $sortedFindings) {
            $name = & $e $f.GpoName
            if ($PageById.ContainsKey($f.GpoId)) { $name = "<a href=""$(& $e $PageById[$f.GpoId])"">$name</a>" }
            $badge = if ($f.Code -in 'CpasswordFound', 'NoAuthenticatedUsersRead', 'EmptyLinked', 'ReportFailed', 'NonAdminEdit') { 'badge warn' } else { 'badge' }
            $findingRows.Add(@($name, "<span class=""$badge"">$(& $e $f.Code)</span>", $f.Text))
        }
        [void]$sb.AppendLine('<div id="findings">')
        [void]$sb.AppendLine((ConvertTo-HtmlTable -Header $gt.ColGpo, $gt.ColCode, $gt.ColFinding -Row $findingRows))
        [void]$sb.AppendLine('</div>')
    }

    if ($Conflict.Count) {
        [void]$sb.AppendLine('<h2>' + ($gt.H2Conflicts -f $Conflict.Count) + '</h2>')
        [void]$sb.AppendLine('<p class="muted">' + $gt.ConflictsNote + '</p>')
        $pairOf = { param($c) if ($c.PSObject.Properties['GpoPair']) { [string]$c.GpoPair } else { '{0} <> {1}' -f $c.WinnerGpo, $c.OverriddenGpo } }
        $pairGroups = @($Conflict | Group-Object { & $pairOf $_ })
        if ($Conflict.Count -gt 1) {
            $pairRows = [System.Collections.Generic.List[object]]::new()
            foreach ($g in ($pairGroups | Sort-Object @{ Expression = 'Count'; Descending = $true }, Name | Select-Object -First 50)) {
                $pairRows.Add(@((& $e $g.Name), $g.Count))
            }
            [void]$sb.AppendLine('<h3>' + $gt.H3ConflictPairs + '</h3>')
            [void]$sb.AppendLine((ConvertTo-HtmlTable -Header $gt.ColPair, $gt.ColConflicts -Row $pairRows))
            [void]$sb.AppendLine('<h3>' + $gt.H3PairDetails + '</h3>')
        }
        # One collapsed block per GPO pair with a narrow table, so the page stays readable: the GPO names are in the
        # heading, long values are shortened (the full text is in the tooltip and in Conflicts.csv).
        $valueCell = {
            param($gpo, $value)
            '<b>{0}</b><span class="val" title="{2}">{1}</span>' -f (& $e $gpo), (& $e (Limit-Text -Text $value -Length 160)),
            ((& $e $value) -replace '"', '&quot;')
        }
        [void]$sb.AppendLine('<div id="conflicts">')
        $shown = 0
        $maxConflictRows = 1500
        foreach ($group in ($pairGroups | Sort-Object @{ Expression = 'Count'; Descending = $true }, Name)) {
            if ($shown -ge $maxConflictRows) { break }
            $conflictRows = [System.Collections.Generic.List[object]]::new()
            foreach ($c in $group.Group) {
                if ($shown -ge $maxConflictRows) { break }
                $shown++
                $scopeLabel = if ($c.Scope -eq 'Computer') { $gt.ScopeComputerShort } else { $gt.ScopeUserShort }
                $targetList = @([string]$c.Targets -split '; ')
                $targetText = '{0}: {1}{2}' -f $c.TargetCount, (& $e ((@($targetList | Select-Object -First 2)) -join '; ')), $(if ([int]$c.TargetCount -gt 2) { ' &hellip;' } else { '' })
                $targetCell = '<span title="{0}">{1}</span>' -f ((& $e $c.Targets) -replace '"', '&quot;'), $targetText
                $conflictRows.Add(@(
                        ('{0}<span class="val">{1}</span>' -f (& $e $c.Setting), (& $e "$scopeLabel / $($c.Category)")),
                        (& $valueCell $c.WinnerGpo $c.WinnerValue), (& $valueCell $c.OverriddenGpo $c.OverriddenValue), $targetCell))
            }
            [void]$sb.AppendLine(('<details><summary>{0} ({1})</summary>' -f (& $e $group.Name), $group.Count))
            [void]$sb.AppendLine((ConvertTo-HtmlTable -Header $gt.ColSetting, $gt.ColWins, $gt.ColOverridden, $gt.ColLinkTargets `
                        -Row $conflictRows -Class 'compact' -ColumnWidth '31%', '24%', '24%', '21%'))
            [void]$sb.AppendLine('</details>')
        }
        [void]$sb.AppendLine('</div>')
        if ($Conflict.Count -gt $shown) { [void]$sb.AppendLine('<p class="muted">' + $gt.MoreConflicts + '</p>') }
    }

    if ($Delegation.Count) {
        [void]$sb.AppendLine('<h2>' + ($gt.H2Delegations -f $Delegation.Count) + '</h2>')
        [void]$sb.AppendLine('<p class="muted">' + $gt.DelegationsNote + '</p>')
        $delegationRows = [System.Collections.Generic.List[object]]::new()
        foreach ($d in $Delegation) {
            $origin = if ($d.Origin -eq 'OtherDomain') { $gt.OriginOther } else { $gt.OriginOwn }
            $names = @($d.Gpos -split '; ')
            $nameText = (@($names | Select-Object -First 5 | ForEach-Object { & $e $_ }) -join ', ') + $(if ($names.Count -gt 5) { ' &hellip;' } else { '' })
            $share = if ($d.Widespread) { '<span class="badge warn">' + ($gt.XofY -f $d.GpoCount, $d.GpoTotal) + '</span>' } else { $gt.XofY -f $d.GpoCount, $d.GpoTotal }
            $delegationRows.Add(@((& $e $d.Identity), $origin, $share, $nameText))
        }
        [void]$sb.AppendLine('<div id="delegations">')
        [void]$sb.AppendLine((ConvertTo-HtmlTable -Header $gt.ColIdentity, $gt.ColOrigin, $gt.CardGpos, $gt.ColGpoNames -Row $delegationRows))
        [void]$sb.AppendLine('</div>')
    }

    [void]$sb.AppendLine('<h2>' + $gt.H2Links + '</h2>')
    [void]$sb.AppendLine('<p class="muted">' + $gt.LinksNote + '</p>')
    $inventoryByGpoId = @{}
    foreach ($gpo in $Inventory) { $inventoryByGpoId[([string]$gpo.Id).ToLowerInvariant()] = $gpo }
    $filterText = {
        param($gpoId)
        $gpo = $inventoryByGpoId[([string]$gpoId).ToLowerInvariant()]
        if (-not $gpo) { return '' }
        $parts = [System.Collections.Generic.List[string]]::new()
        $permissions = @(if ($gpo.PSObject.Properties['Permissions']) { $gpo.Permissions })
        $apply = @(if ($gpo.PSObject.Properties['SecurityFiltering']) { $gpo.SecurityFiltering })
        $everyone = @($permissions | Where-Object { -not $_.Denied -and $_.Permission -eq 'GpoApply' -and ($_.Sid -in 'S-1-5-11', 'S-1-1-0' -or ([string]$_.Sid) -like '*-515') })
        if ($apply.Count -gt 0 -and $everyone.Count -eq 0) {
            $parts.Add('<span class="badge warn">' + $gt.BadgeFiltered + '</span> ' + ((@($apply | Select-Object -First 4 | ForEach-Object { & $e $_ })) -join ', ') + $(if ($apply.Count -gt 4) { ' &hellip;' } else { '' }))
        }
        if ($gpo.PSObject.Properties['WmiFilterName'] -and $gpo.WmiFilterName) { $parts.Add('<span class="badge">WMI</span> ' + (& $e $gpo.WmiFilterName)) }
        $parts -join '<br>'
    }
    $effectiveByTarget = @{}
    foreach ($row in $EffectiveOrder) {
        if (-not $effectiveByTarget.ContainsKey($row.Target)) { $effectiveByTarget[$row.Target] = [System.Collections.Generic.List[object]]::new() }
        $effectiveByTarget[$row.Target].Add($row)
    }
    $ordered = @($Container | Sort-Object { '{0}{1}' -f $(if ($_.Scope -eq 'Site') { '1' } else { '0' }), (Get-ContainerSortKey $_.DistinguishedName) })
    foreach ($c in $ordered) {
        $indent = if ($c.Scope -eq 'Site') { 0 } else { Get-ContainerDepth $c.DistinguishedName }
        $badges = ''
        if ($c.BlockInheritance) { $badges += ' <span class="badge warn">' + $gt.BadgeInheritanceBlocked + '</span>' }
        if ($c.ReadError) { $badges += ' <span class="badge warn">' + $gt.BadgeReadError + '</span>' }
        $badges += " <span class=""badge"">$(@($c.Links).Count)$($gt.LinksSuffix)</span>"
        [void]$sb.AppendLine("<details style=""margin-left:$($indent * 1.5)em""><summary>$(& $e $c.Scope): $(& $e $c.Name)$badges</summary>")
        [void]$sb.AppendLine("<p class=""muted"">$(& $e $c.DistinguishedName)</p>")
        if ($c.ReadError) { [void]$sb.AppendLine("<p class=""finding"">$(& $e $c.ReadError)</p>") }

        $linkRows = [System.Collections.Generic.List[object]]::new()
        foreach ($l in $c.Links) {
            $linkRows.Add(@(
                    $l.Order, (& $e $l.GpoName),
                    $(if ($l.Enabled) { $gt.Yes } else { '<span class="badge warn">' + $gt.No + '</span>' }),
                    $(if ($l.Enforced) { '<span class="badge">' + $gt.Yes + '</span>' } else { $gt.No })
                ))
        }
        [void]$sb.AppendLine('<h3>' + $gt.H3DirectLinks + '</h3>')
        [void]$sb.AppendLine((ConvertTo-HtmlTable -Header $gt.ColLinkOrder, $gt.ColGpo, $gt.ColEnabled, $gt.ColEnforced -Row $linkRows -EmptyText $gt.NoDirectLinks))

        if ($effectiveByTarget.ContainsKey($c.DistinguishedName)) {
            $effRows = [System.Collections.Generic.List[object]]::new()
            foreach ($r in $effectiveByTarget[$c.DistinguishedName]) {
                $effRows.Add(@($r.Precedence, (& $e $r.GpoName), (& $e $r.LinkedAt), $r.LinkOrder,
                        $(if ($r.Enforced) { '<span class="badge">' + $gt.Yes + '</span>' } else { $gt.No }), (& $filterText $r.GpoId)))
            }
            [void]$sb.AppendLine('<h3>' + $gt.H3EffectiveOrder + '</h3>')
            [void]$sb.AppendLine((ConvertTo-HtmlTable -Header $gt.ColPrecedence, $gt.ColGpo, $gt.ColLinkedAt, $gt.ColLinkOrder, $gt.ColEnforced, $gt.ColFilter -Row $effRows -EmptyText $gt.NoEffective))
        }
        [void]$sb.AppendLine('</details>')
    }

    [void]$sb.AppendLine('<h2>' + $gt.H2Changes + '</h2>')
    $changeRows = [System.Collections.Generic.List[object]]::new()
    foreach ($c in ($ChangeLog | Sort-Object Date -Descending | Select-Object -First $MaxChangeRows)) {
        $changeRows.Add((Format-ChangeRow -Change $c -IncludeGpo))
    }
    [void]$sb.AppendLine((ConvertTo-HtmlTable -Header $gt.ColDate, $gt.ColChange, $gt.ColGpo, $gt.ColDetails, $gt.ColRecordedBy, $gt.ColChangedPerAd -Row $changeRows))

    ConvertTo-HtmlPage -Title "$($gt.GpoDocTitle.TrimEnd(': ')) $DomainName" -Body $sb.ToString()
}

#region Comparison of two documentation runs

function Import-GPORun {
    <#
    .SYNOPSIS
        Loads the CSV files of one New-GPODocumentation run folder.
    .DESCRIPTION
        Reads Inventory.csv, Links.csv, Settings.csv and (if present) LinkTargets.csv (Containers.csv in runs of
        versions before 1.12.0). Runs created by older
        versions without GpoId in Settings.csv or without LinkTargets.csv are supported.
    .PARAMETER Path
        Run folder, e.g. D:\Docs\customer.local\20261207-153000.
    .OUTPUTS
        System.Management.Automation.PSCustomObject
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )

    $root = (Resolve-Path -LiteralPath $Path -ErrorAction Stop).ProviderPath
    foreach ($required in 'Inventory.csv', 'Links.csv', 'Settings.csv') {
        if (-not (Test-Path -LiteralPath (Join-Path $root $required))) {
            throw "'$root' is not a GPODocumentation run folder ($required is missing)."
        }
    }
    $readCsv = {
        param($folder, $name)
        $file = Join-Path $folder $name
        if (Test-Path -LiteralPath $file) { @(Import-Csv -LiteralPath $file -Delimiter ';' -Encoding UTF8) }
    }

    $inventory = @(& $readCsv $root 'Inventory.csv')
    $idByName = @{}
    foreach ($gpo in $inventory) { $idByName[$gpo.DisplayName] = $gpo.Id.ToLowerInvariant() }

    $links = @(
        foreach ($l in (& $readCsv $root 'Links.csv')) {
            [pscustomobject]@{
                Scope              = $l.Scope
                Target             = $l.Target
                InheritanceBlocked = $l.InheritanceBlocked -eq 'True'
                Order              = [int]$l.Order
                GpoId              = $l.GpoId.ToLowerInvariant()
                GpoName            = $l.GpoName
                Enabled            = $l.Enabled -eq 'True'
                Enforced           = $l.Enforced -eq 'True'
            }
        }
    )

    $settings = @(
        foreach ($s in (& $readCsv $root 'Settings.csv')) {
            $id = if ($s.PSObject.Properties['GpoId'] -and $s.GpoId) { $s.GpoId.ToLowerInvariant() } else { $idByName[$s.GpoName] }
            if (-not $id) { continue }
            [pscustomobject]@{
                GpoId = $id; Scope = $s.Scope; Category = $s.Category; Setting = $s.Setting; Value = $s.Value
                Comment = $(if ($s.PSObject.Properties['Comment']) { $s.Comment } else { '' }); Source = ''
            }
        }
    )

    $leaf = Split-Path -Path $root -Leaf
    $time = if ($leaf -match '^\d{8}-\d{6}$') {
        [datetime]::ParseExact($leaf, 'yyyyMMdd-HHmmss', [System.Globalization.CultureInfo]::InvariantCulture)
    } else {
        (Get-Item -LiteralPath (Join-Path $root 'Inventory.csv')).LastWriteTime
    }

    [pscustomobject]@{
        Path       = $root
        Label      = $leaf
        Domain     = Split-Path -Path (Split-Path -Path $root -Parent) -Leaf
        Time       = $time
        Inventory  = $inventory
        Links      = $links
        Settings   = $settings
        LinkTargets = if (Test-Path -LiteralPath (Join-Path $root 'LinkTargets.csv')) { @(& $readCsv $root 'LinkTargets.csv') }
        elseif (Test-Path -LiteralPath (Join-Path $root 'Containers.csv')) { @(& $readCsv $root 'Containers.csv') } else { $null }
    }
}

function New-GPORunChange {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$Area,
        [Parameter(Mandatory)][string]$Change,
        [string]$GpoName,
        [string]$Target,
        [string]$Scope,
        [string]$Category,
        [string]$Item,
        [string]$OldValue,
        [string]$NewValue
    )

    [pscustomobject]@{
        Area     = $Area
        Change   = $Change
        GpoName  = $GpoName
        Target   = $Target
        Scope    = $Scope
        Category = $Category
        Item     = $Item
        OldValue = $OldValue
        NewValue = $NewValue
    }
}

function Compare-GPORunData {
    <#
    .SYNOPSIS
        Compares two loaded runs (Import-GPORun) and returns every difference.
    .DESCRIPTION
        Area values: GPO (added, removed, renamed, status, WMI filter, security filtering, owner, description),
        Link (added, removed, Link Order, enforced, enabled), LinkTarget (new/removed OU or site, the targets a GPO
        can be linked to), Inheritance
        (Block Inheritance) and Setting (added, removed, changed value, only for GPOs present in both runs).
        GPOs are matched by their id, so a renamed GPO is reported as rename and not as remove plus add.
    .OUTPUTS
        System.Management.Automation.PSCustomObject
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [object]$Reference,

        [Parameter(Mandatory)]
        [object]$Difference
    )

    $byId = {
        param($run)
        $table = @{}
        foreach ($g in $run.Inventory) { $table[$g.Id.ToLowerInvariant()] = $g }
        $table
    }
    $refGpo = & $byId $Reference
    $difGpo = & $byId $Difference
    $groupSettings = {
        param($run)
        $table = @{}
        foreach ($s in $run.Settings) {
            if (-not $table.ContainsKey($s.GpoId)) { $table[$s.GpoId] = [System.Collections.Generic.List[object]]::new() }
            $table[$s.GpoId].Add($s)
        }
        $table
    }
    $refSettings = & $groupSettings $Reference
    $difSettings = & $groupSettings $Difference
    $settingCount = { param($table, $id) if ($table.ContainsKey($id)) { $table[$id].Count } else { 0 } }
    $nameOf = { param($id) if ($difGpo.ContainsKey($id)) { $difGpo[$id].DisplayName } else { $refGpo[$id].DisplayName } }

    $gt = Get-GPOText
    $fields = @(
        @{ Property = 'DisplayName'; Label = 'Name' }
        @{ Property = 'Status'; Label = 'Status' }
        @{ Property = 'WmiFilterName'; Label = $gt.LblWmiFilter }
        @{ Property = 'SecurityFiltering'; Label = $gt.CmpSecurityFiltering }
        @{ Property = 'Owner'; Label = 'Owner' }
        @{ Property = 'Description'; Label = $gt.ColComment }
    )
    $changes = [System.Collections.Generic.List[object]]::new()

    foreach ($id in ($difGpo.Keys | Sort-Object { $difGpo[$_].DisplayName })) {
        $new = $difGpo[$id]
        if (-not $refGpo.ContainsKey($id)) {
            $changes.Add((New-GPORunChange -Area GPO -Change Added -GpoName $new.DisplayName -Item 'GPO' `
                        -NewValue ($gt.CmpSettingsCount -f $new.Status, (& $settingCount $difSettings $id))))
            continue
        }
        $old = $refGpo[$id]
        foreach ($field in $fields) {
            $oldValue = [string]$old.($field.Property)
            $newValue = [string]$new.($field.Property)
            if ($oldValue -ne $newValue) {
                $changes.Add((New-GPORunChange -Area GPO -Change Changed -GpoName $new.DisplayName -Item $field.Label `
                            -OldValue $oldValue -NewValue $newValue))
            }
        }
    }
    foreach ($id in ($refGpo.Keys | Sort-Object { $refGpo[$_].DisplayName })) {
        if (-not $difGpo.ContainsKey($id)) {
            $changes.Add((New-GPORunChange -Area GPO -Change Removed -GpoName $refGpo[$id].DisplayName -Item 'GPO' `
                        -OldValue ($gt.CmpSettingsCount -f $refGpo[$id].Status, (& $settingCount $refSettings $id))))
        }
    }

    $linkTable = {
        param($run)
        $table = @{}
        foreach ($l in $run.Links) { $table['{0}|{1}' -f $l.GpoId, $l.Target.ToLowerInvariant()] = $l }
        $table
    }
    $refLink = & $linkTable $Reference
    $difLink = & $linkTable $Difference
    $linkText = { param($l) $gt.CmpLinkText -f $l.Order, $l.Enforced, $l.Enabled }
    foreach ($key in ($difLink.Keys | Sort-Object)) {
        $new = $difLink[$key]
        if (-not $refLink.ContainsKey($key)) {
            $changes.Add((New-GPORunChange -Area Link -Change Added -GpoName $new.GpoName -Target $new.Target `
                        -Item 'Link' -NewValue (& $linkText $new)))
            continue
        }
        $old = $refLink[$key]
        foreach ($field in @(@('Order', $gt.ColLinkOrder), @('Enforced', $gt.ColEnforced), @('Enabled', $gt.ColEnabled))) {
            if ($old.($field[0]) -ne $new.($field[0])) {
                $changes.Add((New-GPORunChange -Area Link -Change Changed -GpoName $new.GpoName -Target $new.Target `
                            -Item $field[1] -OldValue ([string]$old.($field[0])) -NewValue ([string]$new.($field[0]))))
            }
        }
    }
    foreach ($key in ($refLink.Keys | Sort-Object)) {
        if (-not $difLink.ContainsKey($key)) {
            $old = $refLink[$key]
            $changes.Add((New-GPORunChange -Area Link -Change Removed -GpoName $old.GpoName -Target $old.Target `
                        -Item 'Link' -OldValue (& $linkText $old)))
        }
    }

    $linkTargetTable = {
        param($run)
        $table = @{}
        if ($run.LinkTargets) {
            foreach ($c in $run.LinkTargets) {
                $table[$c.DistinguishedName.ToLowerInvariant()] = [pscustomobject]@{
                    Dn = $c.DistinguishedName; Blocked = $c.BlockInheritance -eq 'True'
                }
            }
        } else {
            foreach ($l in $run.Links) {
                $table[$l.Target.ToLowerInvariant()] = [pscustomobject]@{ Dn = $l.Target; Blocked = $l.InheritanceBlocked }
            }
        }
        $table
    }
    $refTarget = & $linkTargetTable $Reference
    $difTarget = & $linkTargetTable $Difference
    $bothHaveTargets = $Reference.LinkTargets -and $Difference.LinkTargets
    foreach ($key in ($difTarget.Keys | Sort-Object)) {
        $new = $difTarget[$key]
        if (-not $refTarget.ContainsKey($key)) {
            if ($bothHaveTargets) { $changes.Add((New-GPORunChange -Area LinkTarget -Change Added -Target $new.Dn -Item 'Link target')) }
            continue
        }
        if ($refTarget[$key].Blocked -ne $new.Blocked) {
            $changes.Add((New-GPORunChange -Area Inheritance -Change Changed -Target $new.Dn -Item 'Block Inheritance' `
                        -OldValue ([string]$refTarget[$key].Blocked) -NewValue ([string]$new.Blocked)))
        }
    }
    if ($bothHaveTargets) {
        foreach ($key in ($refTarget.Keys | Sort-Object)) {
            if (-not $difTarget.ContainsKey($key)) {
                $changes.Add((New-GPORunChange -Area LinkTarget -Change Removed -Target $refTarget[$key].Dn -Item 'Link target'))
            }
        }
    }

    $settingIds = @($difGpo.Keys | Where-Object { $refGpo.ContainsKey($_) } | Sort-Object { $difGpo[$_].DisplayName })
    foreach ($id in $settingIds) {
        $refRows = if ($refSettings.ContainsKey($id)) { $refSettings[$id] } else { @() }
        $difRows = if ($difSettings.ContainsKey($id)) { $difSettings[$id] } else { @() }
        foreach ($row in (Compare-GPOSettingRow -ReferenceRow $refRows -DifferenceRow $difRows)) {
            $change = switch ($row.Status) {
                'OnlyInReference' { 'Removed' }
                'OnlyInDifference' { 'Added' }
                default { 'Changed' }
            }
            $changes.Add((New-GPORunChange -Area Setting -Change $change -GpoName $difGpo[$id].DisplayName `
                        -Scope $row.Scope -Category $row.Category -Item $row.Setting `
                        -OldValue $row.ReferenceValue -NewValue $row.DifferenceValue))
        }
    }
    $changes
}

function New-GPORunComparePage {
    <#
    .SYNOPSIS
        Renders the result of Compare-GPORunData as HTML.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [object]$Reference,

        [Parameter(Mandatory)]
        [object]$Difference,

        [AllowEmptyCollection()]
        [object[]]$Result = @(),

        [string]$Title = (Get-GPOText).RunCompareTitle
    )

    $e = { param($v) ConvertTo-HtmlText $v }
    $gt = Get-GPOText
    $badge = {
        param($change)
        switch ($change) {
            'Added' { '<span class="badge ok">' + $gt.BadgeNew + '</span>' }
            'Removed' { '<span class="badge warn">' + $gt.BadgeRemoved + '</span>' }
            default { '<span class="badge">' + $gt.BadgeChanged + '</span>' }
        }
    }
    $count = { param($area) @($Result | Where-Object { $_.Area -eq $area }).Count }
    $itemText = { param($r) & $e $r.Item }

    $sb = [System.Text.StringBuilder]::new()
    [void]$sb.AppendLine("<h1>$(& $e $Title)</h1>")
    [void]$sb.AppendLine((ConvertTo-HtmlKeyValueTable -Data ([ordered]@{
                    $gt.LblDomain     = & $e $Reference.Domain
                    $gt.LblReference  = & $e ('{0} ({1})' -f $Reference.Label, $Reference.Time.ToString($gt.DateFormat))
                    $gt.LblComparison = & $e ('{0} ({1})' -f $Difference.Label, $Difference.Time.ToString($gt.DateFormat))
                })))
    [void]$sb.AppendLine((('<div class="cards"><span><b>{0}</b>' + $gt.CardGpoChanges + '</span><span><b>{1}</b>' + $gt.CardLinks + '</span>' +
            '<span><b>{2}</b>' + $gt.CardTargetsInheritance + '</span><span><b>{3}</b>' + $gt.CardSettings + '</span></div>') -f
        (& $count 'GPO'), (& $count 'Link'), ((& $count 'LinkTarget') + (& $count 'Inheritance')), (& $count 'Setting')))

    if ($Result.Count -eq 0) {
        [void]$sb.AppendLine('<p class="finding ok">' + $gt.NoChangesBetween + '</p>')
    }

    $gpoRows = [System.Collections.Generic.List[object]]::new()
    foreach ($r in ($Result | Where-Object { $_.Area -eq 'GPO' })) {
        $gpoRows.Add(@((& $badge $r.Change), (& $e $r.GpoName), (& $itemText $r), (& $e $r.OldValue), (& $e $r.NewValue)))
    }
    if ($gpoRows.Count) {
        [void]$sb.AppendLine('<h2>' + $gt.H2Gpos + '</h2>')
        [void]$sb.AppendLine((ConvertTo-HtmlTable -Header $gt.ColChange, $gt.ColGpo, $gt.ColItem, $gt.ColBefore, $gt.ColAfter -Row $gpoRows))
    }

    $linkRows = [System.Collections.Generic.List[object]]::new()
    foreach ($r in ($Result | Where-Object { $_.Area -eq 'Link' })) {
        $linkRows.Add(@((& $badge $r.Change), (& $e $r.GpoName), (& $e $r.Target), (& $itemText $r), (& $e $r.OldValue), (& $e $r.NewValue)))
    }
    if ($linkRows.Count) {
        [void]$sb.AppendLine('<h2>' + $gt.CardLinks + '</h2>')
        [void]$sb.AppendLine((ConvertTo-HtmlTable -Header $gt.ColChange, $gt.ColGpo, $gt.ColLinkedWith, $gt.ColItem, $gt.ColBefore, $gt.ColAfter -Row $linkRows))
    }

    $targetRows = [System.Collections.Generic.List[object]]::new()
    foreach ($r in ($Result | Where-Object { $_.Area -in 'LinkTarget', 'Inheritance' })) {
        $targetRows.Add(@((& $badge $r.Change), (& $e $r.Target), (& $e $r.Item), (& $e $r.OldValue), (& $e $r.NewValue)))
    }
    if ($targetRows.Count) {
        [void]$sb.AppendLine('<h2>' + $gt.H2LinkTargets + '</h2>')
        [void]$sb.AppendLine((ConvertTo-HtmlTable -Header $gt.ColChange, $gt.ColLinkTarget, $gt.ColItem, $gt.ColBefore, $gt.ColAfter -Row $targetRows))
    }

    $settingResult = @($Result | Where-Object { $_.Area -eq 'Setting' })
    if ($settingResult.Count) {
        [void]$sb.AppendLine('<h2>' + $gt.CardSettings + '</h2>')
        foreach ($group in ($settingResult | Group-Object GpoName | Sort-Object Name)) {
            [void]$sb.AppendLine("<details><summary>$(& $e $group.Name) <span class=""badge"">$($group.Count)</span></summary>")
            $rows = [System.Collections.Generic.List[object]]::new()
            foreach ($r in ($group.Group | Sort-Object Scope, Category, Item)) {
                $scopeLabel = if ($r.Scope -eq 'Computer') { $gt.ScopeComputerShort } else { $gt.ScopeUserShort }
                $rows.Add(@((& $badge $r.Change), (& $e "$scopeLabel / $($r.Category)"), (& $e $r.Item), (& $e $r.OldValue), (& $e $r.NewValue)))
            }
            [void]$sb.AppendLine((ConvertTo-HtmlTable -Header $gt.ColChange, $gt.ColArea, $gt.ColSetting, $gt.ColBefore, $gt.ColAfter -Row $rows))
            [void]$sb.AppendLine('</details>')
        }
    }
    ConvertTo-HtmlPage -Title $Title -Body $sb.ToString()
}

function Compare-GPODocumentation {
    <#
    .SYNOPSIS
        Compares two New-GPODocumentation runs: what changed between an earlier and a newer assessment.
    .DESCRIPTION
        Reports added, removed and renamed GPOs, status / WMI filter / security filtering / owner changes,
        added, removed and changed links (Link Order, enforced, enabled), new or removed OUs, Block Inheritance
        changes and every added, removed or changed setting of the GPOs that exist in both runs.
        Works offline on the CSV files of the run folders, no access to Active Directory is needed.
    .PARAMETER ReferencePath
        Run folder of the earlier state.
    .PARAMETER DifferencePath
        Run folder of the newer state.
    .PARAMETER DomainPath
        Domain folder <OutputPath>\<domain>. The two most recent runs in it are compared.
    .PARAMETER OutputPath
        Folder for GPORunCompare_<ref>_vs_<new>.html and .csv. Nothing is written when omitted.
    .PARAMETER Quiet
        Suppress the console summary of the changes. The result objects are still returned.
    .PARAMETER Language
        Language of the HTML report and of the labels in the result: de (German, default) or en (English).
    .EXAMPLE
        Compare-GPODocumentation -DomainPath D:\Docs\customer.local -OutputPath D:\Docs\customer.local\Comparisons
    .EXAMPLE
        Compare-GPODocumentation -ReferencePath D:\Docs\customer.local\20261001-090000 `
            -DifferencePath D:\Docs\customer.local\20261207-153000 -OutputPath D:\Reports
    .OUTPUTS
        System.Management.Automation.PSCustomObject
    #>
    [CmdletBinding(DefaultParameterSetName = 'Runs')]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory, ParameterSetName = 'Runs')]
        [ValidateScript({ Assert-ExistingFolder $_ })]
        [string]$ReferencePath,

        [Parameter(Mandatory, ParameterSetName = 'Runs')]
        [ValidateScript({ Assert-ExistingFolder $_ })]
        [string]$DifferencePath,

        [Parameter(Mandatory, ParameterSetName = 'Latest')]
        [ValidateScript({ Assert-ExistingFolder $_ })]
        [string]$DomainPath,

        [ValidateScript({ Assert-FolderPath $_ })]
        [string]$OutputPath,

        [switch]$Quiet,

        [ValidateSet('de', 'en')]
        [string]$Language = 'de'
    )

    if ($OutputPath) { $OutputPath = $PSCmdlet.GetUnresolvedProviderPathFromPSPath($OutputPath) }
    if ($PSCmdlet.ParameterSetName -eq 'Runs') {
        $referenceFull = $PSCmdlet.GetUnresolvedProviderPathFromPSPath($ReferencePath).TrimEnd('\', '/')
        $differenceFull = $PSCmdlet.GetUnresolvedProviderPathFromPSPath($DifferencePath).TrimEnd('\', '/')
        if ($referenceFull -eq $differenceFull) {
            throw "ReferencePath and DifferencePath are the same folder ('$ReferencePath'), there is nothing to compare."
        }
    }
    if ($PSCmdlet.ParameterSetName -eq 'Latest') {
        $runs = @(Get-ChildItem -LiteralPath $DomainPath -Directory -ErrorAction Stop |
                Where-Object { $_.Name -match '^\d{8}-\d{6}$' -and (Test-Path -LiteralPath (Join-Path $_.FullName 'Inventory.csv')) } |
                Sort-Object Name)
        if ($runs.Count -lt 2) {
            throw "Fewer than two documentation runs found in '$DomainPath'; run New-GPODocumentation again first."
        }
        $ReferencePath = $runs[-2].FullName
        $DifferencePath = $runs[-1].FullName
    }

    $reference = Import-GPORun -Path $ReferencePath
    $difference = Import-GPORun -Path $DifferencePath
    if ($reference.Time -gt $difference.Time) {
        Write-Warning "The reference ($($reference.Label)) is newer than the comparison ($($difference.Label))."
    }
    $previousLanguage = $script:ReportLanguage
    $script:ReportLanguage = $Language
    try {
        $result = @(Compare-GPORunData -Reference $reference -Difference $difference)
        if ($OutputPath) {
            $null = New-Item -ItemType Directory -Path $OutputPath -Force
            $stem = Join-Path $OutputPath ('GPORunCompare_{0}_vs_{1}' -f $reference.Label, $difference.Label)
            Write-Utf8File -Path "$stem.html" -Content (New-GPORunComparePage -Reference $reference -Difference $difference -Result $result)
            Write-CsvFile -Path "$stem.csv" -InputObject $result
            Write-Verbose "Report written to $stem.html"
        }
    } finally {
        $script:ReportLanguage = $previousLanguage
    }
    if (-not $Quiet) {
        Show-GPORunComparison -Result $result -ReferenceLabel ('{0} ({1})' -f $reference.Label, $reference.Time.ToString('yyyy-MM-dd HH:mm')) `
            -DifferenceLabel ('{0} ({1})' -f $difference.Label, $difference.Time.ToString('yyyy-MM-dd HH:mm'))
        if ($OutputPath) { Write-ConsoleLine ('  Report: {0}.html' -f $stem) 'Cyan'; Write-ConsoleLine '' }
    }
    $result
}

#endregion

#region Security checks, conflicts and run housekeeping

function Get-GPOCpassword {
    <#
    .SYNOPSIS
        Finds Group Policy Preferences files with a cpassword attribute in SYSVOL (MS14-025).
    .DESCRIPTION
        GPP items such as local users, services, scheduled tasks, data sources, drive maps and printers could store
        a password in Groups.xml, Services.xml, ScheduledTasks.xml, DataSources.xml, Drives.xml or Printers.xml.
        The cpassword is encrypted with a publicly known key and therefore must be treated as a clear text password.
        The password value is never returned or logged, only the file name. A GPO folder that cannot be read is
        returned with ReadError set (never silently treated as clean).
        Runs with the network identity of the session, so it works with -Credential of New-GPODocumentation.
    .PARAMETER GpoId
        GPO ids (GUIDs) to check.
    .PARAMETER Domain
        DNS name of the domain (part of the SYSVOL path).
    .PARAMETER Server
        Domain controller whose SYSVOL share is read.
    .PARAMETER PoliciesPath
        Path of the Policies folder; overrides the path built from Domain and Server.
    .EXAMPLE
        Get-GPOCpassword -GpoId (Get-GPO -All).Id -Domain corp.local -Server dc01.corp.local
    .OUTPUTS
        System.Management.Automation.PSCustomObject
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string[]]$GpoId,

        [ValidateScript({ Assert-DnsHostName $_ 'domain name' })]
        [string]$Domain,

        [ValidateScript({ Assert-DnsHostName $_ 'server name' })]
        [string]$Server,

        [string]$PoliciesPath
    )

    if (-not $PoliciesPath) {
        if (-not $Domain -or -not $Server) { throw 'Specify -Domain and -Server, or -PoliciesPath.' }
        $PoliciesPath = '\\{0}\SYSVOL\{1}\Policies' -f $Server.Trim(), $Domain.Trim()
    }
    $fileNames = 'Groups.xml', 'Services.xml', 'ScheduledTasks.xml', 'DataSources.xml', 'Drives.xml', 'Printers.xml'
    foreach ($id in $GpoId) {
        $folder = Join-Path $PoliciesPath ('{{{0}}}' -f $id.Trim('{', '}'))
        if (-not (Test-Path -LiteralPath $folder)) {
            [pscustomobject]@{ GpoId = $id; File = $null; ReadError = "Folder not found: $folder" }
            continue
        }
        try {
            $files = @(Get-ChildItem -LiteralPath $folder -Recurse -File -Include $fileNames -ErrorAction Stop)
            foreach ($file in $files) {
                if (Select-String -LiteralPath $file.FullName -Pattern 'cpassword\s*=\s*"[^"]+"' -Quiet -ErrorAction Stop) {
                    [pscustomobject]@{ GpoId = $id; File = $file.FullName.Substring($folder.Length).TrimStart('\'); ReadError = $null }
                }
            }
        } catch {
            [pscustomobject]@{ GpoId = $id; File = $null; ReadError = $_.Exception.Message }
        }
    }
}

function Get-GPORegistryPolicy {
    <#
    .SYNOPSIS
        Reads the registry values of a registry.pol file (administrative templates and other registry based policies).
    .DESCRIPTION
        The GPO report does not contain the registry key and value that an administrative template setting writes,
        they are only stored in registry.pol (PReg format) in SYSVOL (Machine\registry.pol and User\registry.pol)
        and in GPO backups. The result (key, value name, type, data) is what tools such as
        https://gpsearch.azurewebsites.net/ use to look a policy up.
        Special entries are returned with their Action: Set, DeleteValue (**Del.), DeleteValues (**DeleteValues or
        **DelVals), DeleteKeys (**DeleteKeys) and SecureKey (**SecureKey).
    .PARAMETER Path
        Path of a registry.pol file.
    .EXAMPLE
        Get-GPORegistryPolicy -Path '\\dc01\SYSVOL\corp.local\Policies\{GUID}\Machine\registry.pol'
    .OUTPUTS
        System.Management.Automation.PSCustomObject with Key, ValueName, Type, Data, Action
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [ValidateScript({ if (Test-Path -LiteralPath $_ -PathType Leaf) { $true } else { throw "The file '$_' does not exist." } })]
        [string]$Path
    )

    $bytes = [System.IO.File]::ReadAllBytes((Resolve-Path -LiteralPath $Path).ProviderPath)
    # "PReg" signature (0x67655250) followed by the version (1).
    if ($bytes.Length -lt 8 -or [System.BitConverter]::ToUInt32($bytes, 0) -ne 0x67655250) {
        throw "'$Path' is not a registry.pol (PReg) file."
    }
    $unicode = [System.Text.Encoding]::Unicode
    $state = @{ Position = 8 }
    $readString = {
        $start = $state.Position
        while ($state.Position + 1 -lt $bytes.Length -and -not ($bytes[$state.Position] -eq 0 -and $bytes[$state.Position + 1] -eq 0)) {
            $state.Position += 2
        }
        if ($state.Position + 1 -ge $bytes.Length) { throw 'Truncated registry.pol.' }
        $text = $unicode.GetString($bytes, $start, $state.Position - $start)
        $state.Position += 2
        $text
    }
    $typeName = @{ 0 = 'REG_NONE'; 1 = 'REG_SZ'; 2 = 'REG_EXPAND_SZ'; 3 = 'REG_BINARY'; 4 = 'REG_DWORD'; 5 = 'REG_DWORD_BIG_ENDIAN'
        6 = 'REG_LINK'; 7 = 'REG_MULTI_SZ'; 8 = 'REG_RESOURCE_LIST'; 11 = 'REG_QWORD' }

    while ($state.Position -lt $bytes.Length) {
        if ($bytes[$state.Position] -ne 0x5B) { throw "Malformed registry.pol at offset $($state.Position)." }
        $state.Position += 2
        $key = & $readString
        $state.Position += 2
        $valueName = & $readString
        $state.Position += 2
        if ($state.Position + 12 -gt $bytes.Length) { throw 'Truncated registry.pol.' }
        $type = [System.BitConverter]::ToUInt32($bytes, $state.Position)
        $state.Position += 6
        $size = [int][System.BitConverter]::ToUInt32($bytes, $state.Position)
        $state.Position += 6
        if ($state.Position + $size + 2 -gt $bytes.Length) { throw 'Truncated registry.pol.' }
        $data = New-Object 'byte[]' $size
        [System.Array]::Copy($bytes, $state.Position, $data, 0, $size)
        $state.Position += $size + 2

        $action = 'Set'
        if ($valueName.StartsWith('**del.', [System.StringComparison]::OrdinalIgnoreCase)) {
            $action = 'DeleteValue'
            $valueName = $valueName.Substring(6)
        } elseif ($valueName -in '**DeleteValues', '**DelVals') {
            $action = 'DeleteValues'
            $valueName = ''
        } elseif ($valueName -eq '**DeleteKeys') {
            $action = 'DeleteKeys'
            $valueName = ''
        } elseif ($valueName -eq '**SecureKey') {
            $action = 'SecureKey'
            $valueName = ''
        }

        $text = switch ($type) {
            { $_ -in 1, 2 } { $unicode.GetString($data).TrimEnd([char]0) }
            7 { ($unicode.GetString($data).TrimEnd([char]0) -split [char]0 | Where-Object { $_ }) -join ' | ' }
            4 { if ($size -ge 4) { [string][System.BitConverter]::ToUInt32($data, 0) } else { '' } }
            5 { if ($size -ge 4) { [System.Array]::Reverse($data); [string][System.BitConverter]::ToUInt32($data, 0) } else { '' } }
            11 { if ($size -ge 8) { [string][System.BitConverter]::ToUInt64($data, 0) } else { '' } }
            default {
                if ($size -le 0) { '' }
                elseif ($size -le 32) { [System.BitConverter]::ToString($data) }
                else { '{0} ... ({1} bytes)' -f [System.BitConverter]::ToString($data, 0, 32), $size }
            }
        }
        if ($text.Length -gt 500) { $text = $text.Substring(0, 500) + '...' }
        [pscustomobject]@{
            Key       = $key
            ValueName = $valueName
            Type      = if ($typeName.ContainsKey([int]$type)) { $typeName[[int]$type] } else { 'REG_{0}' -f $type }
            Data      = $text
            Action    = $action
        }
    }
}

function Get-GPORegistrySettingRow {
    <#
    .SYNOPSIS
        Returns the registry values of a GPO (registry.pol in SYSVOL) as setting rows.
    .DESCRIPTION
        Category "Registry-Werte", Setting = <hive>\<key>\<value name>, Value = "<type> = <data>". The rows have
        the same shape as Get-GPOSettingRow, so they appear in the reports, in Settings.csv, in comparisons and in
        the conflict detection. A GPO without registry.pol simply has no rows; a GPO folder that cannot be found
        raises an error (never silently treated as "no registry settings").
    .PARAMETER GpoId
        GPO id (GUID).
    .PARAMETER PoliciesPath
        Policies folder, e.g. \\dc01\SYSVOL\corp.local\Policies.
    .OUTPUTS
        System.Management.Automation.PSCustomObject
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string]$GpoId,

        [Parameter(Mandatory)]
        [string]$PoliciesPath,

        [string]$Source = ''
    )

    $folder = Join-Path $PoliciesPath ('{{{0}}}' -f $GpoId.Trim('{', '}'))
    if (-not (Test-Path -LiteralPath $folder)) { throw "GPO folder not found: $folder" }
    Get-GPORegistryFolderRow -Folder $folder -Source $Source
}

function Get-GPORegistryFolderRow {
    # Registry values of a GPO content folder (SYSVOL GPO folder or <backup>\DomainSysvol\GPO) as setting rows.
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$Folder,
        [string]$Source = ''
    )

    foreach ($scope in 'Computer', 'User') {
        $subFolder = if ($scope -eq 'Computer') { 'Machine' } else { 'User' }
        $hive = if ($scope -eq 'Computer') { 'HKLM' } else { 'HKCU' }
        $file = Join-Path $Folder "$subFolder\registry.pol"
        if (-not (Test-Path -LiteralPath $file)) { continue }
        foreach ($entry in (Get-GPORegistryPolicy -Path $file)) {
            $setting = if ($entry.ValueName) { '{0}\{1}\{2}' -f $hive, $entry.Key, $entry.ValueName } else { '{0}\{1}' -f $hive, $entry.Key }
            $value = switch ($entry.Action) {
                'Set' { '{0} = {1}' -f $entry.Type, $entry.Data }
                'DeleteValue' { 'Delete value' }
                'DeleteValues' { 'Delete all values of the key' }
                'DeleteKeys' { 'Delete key' }
                default { 'Secure key' }
            }
            $lines = if ($entry.Action -eq 'Set') { @("Type=$($entry.Type)", "Data=$($entry.Data)") } else { @("Action=$($entry.Action)") }
            [pscustomobject]@{
                Scope        = $scope
                Category     = 'Registry-Werte'
                Extension    = 'registry.pol'
                Setting      = $setting
                Value        = $value
                Comment      = ''
                Lines        = $lines
                Source       = $Source
                RegHive      = $hive
                RegKey       = $entry.Key
                RegValueName = $entry.ValueName
                RegType      = $(if ($entry.Action -eq 'Set') { $entry.Type } else { $entry.Action })
                RegData      = $(if ($entry.Action -eq 'Set') { $entry.Data } else { '' })
            }
        }
    }
}

function Get-GPORegistryRowBatch {
    <#
    .SYNOPSIS
        Reads the registry values of many GPOs, in parallel on PowerShell 7 and sequentially on Windows PowerShell 5.1.
    .DESCRIPTION
        Returns one object per GPO with GpoId, Row and Error. Parallel processing (ForEach-Object -Parallel) is only
        used on PowerShell 7+ with at least 20 GPOs and -ThrottleLimit greater than 1. Impersonation of an alternate
        credential is bound to a thread, so every parallel worker logs on with the credential itself.
    .PARAMETER GpoId
        GPO ids (GUIDs).
    .PARAMETER PoliciesPath
        Policies folder, e.g. \\dc01\SYSVOL\corp.local\Policies.
    .PARAMETER Credential
        Alternate network credential (as in New-GPODocumentation), applied in every worker.
    .PARAMETER ThrottleLimit
        Maximum number of parallel workers (1 = sequential).
    .OUTPUTS
        System.Management.Automation.PSCustomObject
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [string[]]$GpoId,

        [Parameter(Mandatory)]
        [string]$PoliciesPath,

        [pscredential]$Credential,

        [ValidateRange(1, 64)]
        [int]$ThrottleLimit = 8
    )

    $parallel = $PSVersionTable.PSVersion.Major -ge 7 -and $ThrottleLimit -gt 1 -and $GpoId.Count -ge 20
    if (-not $parallel) {
        foreach ($id in $GpoId) {
            try {
                [pscustomobject]@{ GpoId = $id; Row = @(Get-GPORegistrySettingRow -GpoId $id -PoliciesPath $PoliciesPath); Error = $null }
            } catch {
                [pscustomobject]@{ GpoId = $id; Row = @(); Error = $_.Exception.Message }
            }
        }
        return
    }

    $modulePath = $ExecutionContext.SessionState.Module.Path
    $GpoId | ForEach-Object -ThrottleLimit $ThrottleLimit -Parallel {
        $id = $_
        # The helpers are internal, so the work runs inside the module scope of this worker.
        $workerModule = Get-Module -Name GPODocumentation
        if (-not $workerModule) { $workerModule = Import-Module -Name $using:modulePath -PassThru }
        try {
            $rows = @(& $workerModule {
                    param($gpoId, $policies, $credential)
                    Invoke-AsCredential -Credential $credential -ArgumentList $gpoId, $policies -ScriptBlock {
                        param($innerId, $innerPolicies)
                        Get-GPORegistrySettingRow -GpoId $innerId -PoliciesPath $innerPolicies
                    }
                } $id $using:PoliciesPath $using:Credential)
            [pscustomobject]@{ GpoId = $id; Row = $rows; Error = $null }
        } catch {
            [pscustomobject]@{ GpoId = $id; Row = @(); Error = $_.Exception.Message }
        }
    }
}

function Get-GPOSettingConflict {
    <#
    .SYNOPSIS
        Finds settings that are configured with different values in several GPOs that apply to the same link target.
    .DESCRIPTION
        For every domain/OU the effective GPO order (Get-GPOEffectiveOrder) is evaluated. When the same setting
        (scope, category, name) is configured in more than one GPO with different values, the GPO with the lowest
        precedence number wins and the others are reported as overridden. Identical results for several OUs are
        merged (TargetCount, Targets).
        Only categories where a setting has one value are checked (administrative templates, security settings,
        Windows settings). List-like categories (scripts, software installation, preferences) are skipped.
        Security filtering, WMI filters and site links are not considered.
    .PARAMETER EffectiveOrder
        Output of Get-GPOEffectiveOrder.
    .PARAMETER SettingsByGpoId
        Hashtable GpoId -> setting rows (Scope, Category, Setting, Value) as returned by Get-GPOSettingRow.
    .OUTPUTS
        System.Management.Automation.PSCustomObject
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$EffectiveOrder,

        [Parameter(Mandatory)]
        [hashtable]$SettingsByGpoId,

        [string[]]$Category = @('Administrative Vorlagen', 'Registry-Werte', 'Sicherheitseinstellungen', 'Windows-Einstellungen'),

        [ValidateRange(1, 100)]
        [int]$MaxTarget = 5
    )

    $conflicts = @{}
    foreach ($group in ($EffectiveOrder | Group-Object Target)) {
        $byKey = @{}
        foreach ($entry in ($group.Group | Sort-Object Precedence)) {
            if (-not $SettingsByGpoId.ContainsKey($entry.GpoId)) { continue }
            foreach ($setting in $SettingsByGpoId[$entry.GpoId]) {
                if ($setting.Category -notin $Category) { continue }
                # A running number ("AuditSetting #3") has no stable identity: entry n of one GPO is not entry n of another.
                if ($setting.Setting -match ' #\d+$') { continue }
                # "Not configured" has no effect: it neither conflicts with a value nor overrides one.
                if ($setting.Value -match '^State=NotConfigured(;|$)') { continue }
                $key = '{0}|{1}|{2}' -f $setting.Scope, $setting.Category, $setting.Setting
                if (-not $byKey.ContainsKey($key)) { $byKey[$key] = [System.Collections.Generic.List[object]]::new() }
                $byKey[$key].Add([pscustomobject]@{ Entry = $entry; Setting = $setting })
            }
        }
        foreach ($key in $byKey.Keys) {
            $list = $byKey[$key]
            if ($list.Count -lt 2) { continue }
            $winner = $list[0]
            foreach ($other in ($list | Select-Object -Skip 1)) {
                if ($other.Entry.GpoId -eq $winner.Entry.GpoId -or $other.Setting.Value -eq $winner.Setting.Value) { continue }
                $conflictKey = '{0}|{1}|{2}' -f $key, $winner.Entry.GpoId, $other.Entry.GpoId
                if (-not $conflicts.ContainsKey($conflictKey)) {
                    $conflicts[$conflictKey] = [pscustomobject]@{
                        Scope           = $winner.Setting.Scope
                        Category        = $winner.Setting.Category
                        Setting         = $winner.Setting.Setting
                        WinnerGpo       = $winner.Entry.GpoName
                        WinnerValue     = $winner.Setting.Value
                        OverriddenGpo   = $other.Entry.GpoName
                        OverriddenValue = $other.Setting.Value
                        Target          = [System.Collections.Generic.List[string]]::new()
                    }
                }
                $conflicts[$conflictKey].Target.Add($group.Name)
            }
        }
    }
    # Group the conflicts by the pair of GPOs involved (largest pair first), so it is obvious which GPOs clash.
    $rows = foreach ($conflict in $conflicts.Values) {
        $pair = @($conflict.WinnerGpo, $conflict.OverriddenGpo | Sort-Object { $_.ToLowerInvariant() })
        [pscustomobject]@{
            GpoPair         = '{0} <> {1}' -f $pair[0], $pair[1]
            Scope           = $conflict.Scope
            Category        = $conflict.Category
            Setting         = $conflict.Setting
            WinnerGpo       = $conflict.WinnerGpo
            WinnerValue     = $conflict.WinnerValue
            OverriddenGpo   = $conflict.OverriddenGpo
            OverriddenValue = $conflict.OverriddenValue
            TargetCount     = $conflict.Target.Count
            Targets         = (@($conflict.Target | Select-Object -First $MaxTarget) -join '; ')
        }
    }
    $pairCount = @{}
    foreach ($row in $rows) { $pairCount[$row.GpoPair] = 1 + [int]$pairCount[$row.GpoPair] }
    $rows | Select-Object GpoPair, @{ Name = 'PairConflictCount'; Expression = { $pairCount[$_.GpoPair] } }, Scope, Category, Setting,
    WinnerGpo, WinnerValue, OverriddenGpo, OverriddenValue, TargetCount, Targets |
        Sort-Object @{ Expression = 'PairConflictCount'; Descending = $true }, GpoPair, Scope, Category, Setting, WinnerGpo
}

function Write-GPORunManifest {
    <#
    .SYNOPSIS
        Writes Manifest.sha256 with the SHA256 hash of every file of a documentation run.
    .DESCRIPTION
        The format is compatible with "sha256sum -c" (hash, space, asterisk, relative path with forward slashes).
        Test-GPODocumentationIntegrity verifies a run later, which makes tampering visible (revision proof).
    .PARAMETER RunPath
        Run folder of New-GPODocumentation.
    .OUTPUTS
        System.String (path of the manifest)
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [ValidateScript({ Assert-ExistingFolder $_ })]
        [string]$RunPath
    )

    $root = (Resolve-Path -LiteralPath $RunPath).ProviderPath.TrimEnd('\')
    $manifest = Join-Path $root 'Manifest.sha256'
    $lines = @(
        foreach ($file in (Get-ChildItem -LiteralPath $root -Recurse -File | Where-Object { $_.Name -ne 'Manifest.sha256' } | Sort-Object FullName)) {
            $hash = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
            '{0} *{1}' -f $hash, $file.FullName.Substring($root.Length + 1).Replace('\', '/')
        }
    )
    if ($PSCmdlet.ShouldProcess($manifest, 'Write manifest')) {
        [System.IO.File]::WriteAllLines($manifest, [string[]]$lines, [System.Text.UTF8Encoding]::new($false))
        $manifest
    }
}

function Test-GPODocumentationIntegrity {
    <#
    .SYNOPSIS
        Verifies a documentation run against its Manifest.sha256.
    .DESCRIPTION
        Returns one object per file with Status OK, Modified, Missing or Added (file not in the manifest).
        Works offline. Use -Quiet to get only a boolean.
    .PARAMETER RunPath
        Run folder of New-GPODocumentation.
    .PARAMETER Quiet
        Return $true when every file matches and nothing was added, otherwise $false.
    .EXAMPLE
        Test-GPODocumentationIntegrity -RunPath D:\Docs\customer.local\20261207-153000 | Where-Object Status -ne OK
    .OUTPUTS
        System.Management.Automation.PSCustomObject, or System.Boolean with -Quiet
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject], [bool])]
    param(
        [Parameter(Mandatory)]
        [ValidateScript({ Assert-ExistingFolder $_ })]
        [string]$RunPath,

        [switch]$Quiet
    )

    $root = (Resolve-Path -LiteralPath $RunPath).ProviderPath.TrimEnd('\')
    $manifest = Join-Path $root 'Manifest.sha256'
    if (-not (Test-Path -LiteralPath $manifest)) { throw "No Manifest.sha256 in '$root'; the run was created without a manifest." }

    $expected = [ordered]@{}
    foreach ($line in [System.IO.File]::ReadAllLines($manifest)) {
        if ($line -match '^([0-9a-fA-F]{64}) \*(.+)$') { $expected[$Matches[2]] = $Matches[1].ToLowerInvariant() }
    }
    $result = [System.Collections.Generic.List[object]]::new()
    foreach ($relative in $expected.Keys) {
        $file = Join-Path $root $relative.Replace('/', '\')
        if (-not (Test-Path -LiteralPath $file)) {
            $result.Add([pscustomobject]@{ Path = $relative; Status = 'Missing'; Expected = $expected[$relative]; Actual = $null })
            continue
        }
        $actual = (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash.ToLowerInvariant()
        $status = if ($actual -eq $expected[$relative]) { 'OK' } else { 'Modified' }
        $result.Add([pscustomobject]@{ Path = $relative; Status = $status; Expected = $expected[$relative]; Actual = $actual })
    }
    foreach ($file in (Get-ChildItem -LiteralPath $root -Recurse -File | Where-Object { $_.Name -ne 'Manifest.sha256' })) {
        $relative = $file.FullName.Substring($root.Length + 1).Replace('\', '/')
        if (-not $expected.Contains($relative)) {
            $result.Add([pscustomobject]@{ Path = $relative; Status = 'Added'; Expected = $null; Actual = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash.ToLowerInvariant() })
        }
    }
    if ($Quiet) { return (@($result | Where-Object { $_.Status -ne 'OK' }).Count -eq 0) }
    $result
}

function Remove-GPOOldRun {
    <#
    .SYNOPSIS
        Deletes the oldest documentation runs of a domain and keeps the newest ones.
    .DESCRIPTION
        Only run folders (yyyyMMdd-HHmmss with an Inventory.csv) are touched. ChangeLog.csv, GPOMetadata.csv and the
        State folder are never deleted. At least two runs must be kept so that Compare-GPODocumentation keeps working.
    .PARAMETER DomainPath
        Domain folder <OutputPath>\<domain>.
    .PARAMETER Keep
        Number of newest runs to keep (minimum 2).
    .EXAMPLE
        Remove-GPOOldRun -DomainPath D:\Docs\customer.local -Keep 12 -WhatIf
    .OUTPUTS
        System.Management.Automation.PSCustomObject
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [ValidateScript({ Assert-ExistingFolder $_ })]
        [string]$DomainPath,

        [Parameter(Mandatory)]
        [ValidateRange(2, 1000)]
        [int]$Keep
    )

    $runs = @(Get-ChildItem -LiteralPath $DomainPath -Directory |
            Where-Object { $_.Name -match '^\d{8}-\d{6}$' -and (Test-Path -LiteralPath (Join-Path $_.FullName 'Inventory.csv')) } |
            Sort-Object Name)
    foreach ($run in @($runs | Select-Object -First ([math]::Max(0, $runs.Count - $Keep)))) {
        if ($PSCmdlet.ShouldProcess($run.FullName, 'Remove old documentation run')) {
            Remove-Item -LiteralPath $run.FullName -Recurse -Force -ErrorAction Stop
            [pscustomobject]@{ Removed = $run.FullName }
        }
    }
}

#endregion

#region Console output (plain ASCII, identical on Windows PowerShell 5.1 and PowerShell 7)

# Only ASCII characters are used for structure and symbols, so the output renders the same in every console,
# code page and font. Colors are skipped when the NO_COLOR environment variable is set. All output goes to the
# host (Write-Host); it never pollutes the object pipeline.

function Get-ConsoleWidth {
    [CmdletBinding()]
    [OutputType([int])]
    param()

    $width = 0
    try { $width = [int]$Host.UI.RawUI.WindowSize.Width } catch { $width = 0 }
    if ($width -lt 60) { $width = 100 }
    [math]::Min($width - 1, 140)
}

function Limit-Text {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [AllowNull()][AllowEmptyString()]
        [string]$Text,

        [int]$Length
    )

    if ($null -eq $Text) { return '' }
    $flat = $Text -replace '[\r\n\t]+', ' '
    if ($flat.Length -le $Length) { return $flat }
    if ($Length -le 3) { return $flat.Substring(0, [math]::Max($Length, 0)) }
    $flat.Substring(0, $Length - 3) + '...'
}

function Write-ConsoleLine {
    [CmdletBinding()]
    param(
        [AllowEmptyString()]
        [string]$Text = '',

        [ValidateSet('', 'Black', 'DarkBlue', 'DarkGreen', 'DarkCyan', 'DarkRed', 'DarkMagenta', 'DarkYellow', 'Gray',
            'DarkGray', 'Blue', 'Green', 'Cyan', 'Red', 'Magenta', 'Yellow', 'White')]
        [string]$Color = '',

        [switch]$NoNewline
    )

    $parameters = @{ Object = $Text }
    if ($Color -and -not $env:NO_COLOR) { $parameters.ForegroundColor = $Color }
    if ($NoNewline) { $parameters.NoNewline = $true }
    Write-Host @parameters
}

function Write-ConsoleBox {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Title,

        [string[]]$Line = @(),

        [string]$Color = 'Cyan'
    )

    $width = Get-ConsoleWidth
    $inner = $width - 4
    $border = '+' + ('-' * ($width - 2)) + '+'
    $row = { param($text) '| ' + (Limit-Text -Text $text -Length $inner).PadRight($inner) + ' |' }
    Write-ConsoleLine ''
    Write-ConsoleLine $border $Color
    Write-ConsoleLine (& $row $Title) $Color
    if ($Line.Count -gt 0) {
        Write-ConsoleLine $border $Color
        foreach ($text in $Line) { Write-ConsoleLine (& $row $text) $Color }
    }
    Write-ConsoleLine $border $Color
}

function Write-ConsoleSection {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Title,

        [string]$Color = 'Yellow'
    )

    $head = '-- {0} ' -f $Title
    Write-ConsoleLine ''
    Write-ConsoleLine ($head + ('-' * [math]::Max(3, (Get-ConsoleWidth) - $head.Length))) $Color
}

function Write-ConsoleStatus {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [ValidateSet('OK', 'WARN', 'FAIL', 'INFO', 'ADD', 'DEL', 'CHG')]
        [string]$Status,

        [Parameter(Mandatory)]
        [string]$Message,

        [string]$Detail = ''
    )

    $style = @{
        OK   = @('[ OK ]', 'Green')
        WARN = @('[WARN]', 'Yellow')
        FAIL = @('[FAIL]', 'Red')
        INFO = @('[INFO]', 'Cyan')
        ADD  = @('[ADD ]', 'Green')
        DEL  = @('[DEL ]', 'Red')
        CHG  = @('[CHG ]', 'Yellow')
    }
    $room = (Get-ConsoleWidth) - 8
    Write-ConsoleLine ('{0} {1}' -f $style[$Status][0], (Limit-Text -Text $Message -Length $room)) $style[$Status][1]
    if ($Detail) { Write-ConsoleLine ('       ' + (Limit-Text -Text $Detail -Length $room)) 'DarkGray' }
}

function Write-ConsoleStep {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][int]$Index,
        [Parameter(Mandatory)][int]$Total,
        [Parameter(Mandatory)][string]$Text,
        [string]$Result = ''
    )

    $label = '  [{0}/{1}] {2} ' -f $Index, $Total, $Text
    $dots = '.' * [math]::Max(2, 50 - $label.Length)
    Write-ConsoleLine ($label + $dots + ' ') 'Gray' -NoNewline
    Write-ConsoleLine $Result 'Green'
}

function Write-ConsoleTable {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string[]]$Column,

        [AllowEmptyCollection()]
        [object[]]$Row = @(),

        # One color per row (same order as Row); missing entries use the default color.
        [string[]]$RowColor = @(),

        [string]$Indent = '  '
    )

    if ($Row.Count -eq 0) { return }
    $count = $Column.Count
    $widths = New-Object 'int[]' $count
    for ($c = 0; $c -lt $count; $c++) {
        $widths[$c] = $Column[$c].Length
        foreach ($r in $Row) { $widths[$c] = [math]::Max($widths[$c], ([string]$r[$c] -replace '[\r\n\t]+', ' ').Length) }
    }
    # Shrink the widest column until the table fits into the console.
    $limit = (Get-ConsoleWidth) - $Indent.Length - (3 * $count + 1)
    while (($widths | Measure-Object -Sum).Sum -gt $limit) {
        $widest = 0
        for ($c = 1; $c -lt $count; $c++) { if ($widths[$c] -gt $widths[$widest]) { $widest = $c } }
        if ($widths[$widest] -le 6) { break }
        $widths[$widest]--
    }

    $separator = $Indent + '+' + ((0..($count - 1) | ForEach-Object { '-' * ($widths[$_] + 2) }) -join '+') + '+'
    $format = {
        param($cells)
        $parts = for ($c = 0; $c -lt $count; $c++) { (Limit-Text -Text ([string]$cells[$c]) -Length $widths[$c]).PadRight($widths[$c]) }
        $Indent + '| ' + ($parts -join ' | ') + ' |'
    }
    Write-ConsoleLine $separator 'DarkGray'
    Write-ConsoleLine (& $format $Column) 'Cyan'
    Write-ConsoleLine $separator 'DarkGray'
    for ($i = 0; $i -lt $Row.Count; $i++) {
        $color = if ($i -lt $RowColor.Count) { $RowColor[$i] } else { '' }
        Write-ConsoleLine (& $format $Row[$i]) $color
    }
    Write-ConsoleLine $separator 'DarkGray'
}

function Show-GPODocumentationSummary {
    <#
    .SYNOPSIS
        Prints a summary of a documentation run to the console (plain ASCII, colored).
    .DESCRIPTION
        Reads the CSV files of a New-GPODocumentation run folder, so it also works offline for archived runs.
        New-GPODocumentation calls it at the end of a run unless -Quiet is used. Colors are skipped when the
        NO_COLOR environment variable is set.
    .PARAMETER RunPath
        Run folder, e.g. D:\Docs\customer.local\20261207-153000.
    .PARAMETER Heading
        Additional lines shown in the title box (forest, domain controller, account, ...).
    .PARAMETER MaxFinding
        Maximum number of findings listed in the table.
    .EXAMPLE
        Show-GPODocumentationSummary -RunPath D:\Docs\customer.local\20261207-153000
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [ValidateScript({ Assert-ExistingFolder $_ })]
        [string]$RunPath,

        [string[]]$Heading = @(),

        [ValidateRange(1, 500)]
        [int]$MaxFinding = 20
    )

    $run = Import-GPORun -Path $RunPath
    $findingFile = Join-Path $run.Path 'Findings.csv'
    $finding = @(if (Test-Path -LiteralPath $findingFile) { Import-Csv -LiteralPath $findingFile -Delimiter ';' -Encoding UTF8 })
    # English console texts per finding code (the CSV/HTML texts are German).
    $findingText = @{
        Unlinked            = 'Not linked to any domain, OU or site'
        AllLinksDisabled    = 'All links are disabled'
        AllSettingsDisabled = 'Completely disabled'
        EmptyLinked         = 'Linked but contains no configured settings (no effect)'
        Empty               = 'Contains no configured settings'
        ReportFailed        = 'Report could not be read, content unknown'
        VersionMismatch     = 'AD and SYSVOL version differ (replication issue possible)'
        NoApplyPermission   = 'No account has the Apply Group Policy permission'
        NoAuthenticatedUsersRead = 'Neither Authenticated Users nor Domain Computers can read it (MS16-072)'
        UnknownTrustee      = 'ACL contains unresolved SID(s) (deleted accounts)'
        NonAdminEdit        = 'Non-administrative accounts of the own domain may edit it'
        ForeignDomainEdit   = 'Accounts or groups of other domains may edit it (delegation, check if intended)'
        SettingsNotShown    = 'Settings of a third-party extension (e.g. Citrix) are not shown by the report: skipped, not empty'
        CpasswordFound      = 'GPP cpassword in SYSVOL (MS14-025), treat as clear text password'
        DanglingLink        = 'Link to a GPO that does not exist or is not readable by this account'
        Stale               = 'Not modified for a long time'
        NoComment           = 'No GPO comment maintained'
    }

    $version = $ExecutionContext.SessionState.Module.Version
    $titleLines = @(('Domain: {0}' -f $run.Domain), ('Run:    {0} ({1})' -f $run.Label, $run.Time.ToString('yyyy-MM-dd HH:mm'))) + $Heading
    Write-ConsoleBox -Title ('GPODocumentation {0} - Summary' -f $version) -Line $titleLines

    $linkedIds = @{}
    foreach ($link in $run.Links) { $linkedIds[$link.GpoId] = $true }
    $unlinked = @($run.Inventory | Where-Object { -not $linkedIds.ContainsKey($_.Id.ToLowerInvariant()) }).Count
    $disabled = @($run.Inventory | Where-Object { $_.Status -eq 'AllSettingsDisabled' }).Count
    $emptyLinked = @($finding | Where-Object { $_.Code -eq 'EmptyLinked' }).Count
    $failed = @($finding | Where-Object { $_.Code -eq 'ReportFailed' }).Count
    $count = { param($code) @($finding | Where-Object { $_.Code -eq $code } | Select-Object -ExpandProperty GpoId -Unique).Count }
    $cpassword = & $count 'CpasswordFound'
    $noRead = & $count 'NoAuthenticatedUsersRead'
    $nonAdmin = & $count 'NonAdminEdit'
    $foreignEdit = & $count 'ForeignDomainEdit'
    $notShown = & $count 'SettingsNotShown'
    $unknownTrustee = & $count 'UnknownTrustee'
    $dangling = @($finding | Where-Object { $_.Code -eq 'DanglingLink' }).Count
    $conflictFile = Join-Path $run.Path 'Conflicts.csv'
    $conflictCount = if (Test-Path -LiteralPath $conflictFile) { @(Import-Csv -LiteralPath $conflictFile -Delimiter ';' -Encoding UTF8).Count } else { -1 }
    $linkTargetCount = @($run.Links | Select-Object -ExpandProperty Target -Unique).Count

    Write-ConsoleSection 'Overview'
    Write-ConsoleStatus -Status INFO -Message ('{0} GPOs, {1} domain/OU/site link target(s) with links, {2} links' -f $run.Inventory.Count, $linkTargetCount, $run.Links.Count)
    if ($cpassword) { Write-ConsoleStatus -Status FAIL -Message ('{0} GPO(s) contain a GPP cpassword in SYSVOL (MS14-025), treat it as a clear text password' -f $cpassword) }
    if ($failed) { Write-ConsoleStatus -Status FAIL -Message ('{0} GPO report(s) could not be read, their content is unknown' -f $failed) }
    if ($noRead) { Write-ConsoleStatus -Status WARN -Message ('{0} GPO(s) without read permission for Authenticated Users / Domain Computers (MS16-072)' -f $noRead) }
    if ($nonAdmin) { Write-ConsoleStatus -Status WARN -Message ('{0} GPO(s) can be edited by non-administrative accounts of the own domain' -f $nonAdmin) }
    if ($foreignEdit) { Write-ConsoleStatus -Status INFO -Message ('{0} GPO(s) can be edited by accounts or groups of other domains (delegation, see Delegations.csv)' -f $foreignEdit) }
    if ($unknownTrustee) { Write-ConsoleStatus -Status WARN -Message ('{0} GPO(s) with unresolved SIDs in the ACL' -f $unknownTrustee) }
    if ($notShown) { Write-ConsoleStatus -Status INFO -Message ('{0} GPO(s) with settings of a third-party extension (e.g. Citrix) that the report cannot show: mentioned, not documented or compared' -f $notShown) }
    if ($dangling) { Write-ConsoleStatus -Status WARN -Message ('{0} link(s) point to a GPO that no longer exists' -f $dangling) }
    if ($emptyLinked) { Write-ConsoleStatus -Status WARN -Message ('{0} linked GPO(s) without any setting (no effect)' -f $emptyLinked) }
    else { Write-ConsoleStatus -Status OK -Message 'No linked GPO without settings' }
    if ($unlinked) { Write-ConsoleStatus -Status WARN -Message ('{0} GPO(s) not linked anywhere' -f $unlinked) }
    else { Write-ConsoleStatus -Status OK -Message 'Every GPO is linked' }
    if ($disabled) { Write-ConsoleStatus -Status WARN -Message ('{0} GPO(s) completely disabled' -f $disabled) }
    if ($conflictCount -gt 0) { Write-ConsoleStatus -Status WARN -Message ('{0} setting conflict(s) between effective GPOs (see Conflicts.csv)' -f $conflictCount) }
    elseif ($conflictCount -eq 0) { Write-ConsoleStatus -Status OK -Message 'No setting conflicts between effective GPOs' }

    if ($finding.Count -gt 0) {
        Write-ConsoleSection ('Findings ({0})' -f $finding.Count)
        $priority = @{
            CpasswordFound = 0; NoAuthenticatedUsersRead = 1; ReportFailed = 2; EmptyLinked = 3; NonAdminEdit = 4
            AllSettingsDisabled = 5; UnknownTrustee = 6; DanglingLink = 7; NoApplyPermission = 8; VersionMismatch = 9; ForeignDomainEdit = 10
        }
        $sorted = @($finding | Sort-Object { if ($priority.ContainsKey($_.Code)) { $priority[$_.Code] } else { 20 } }, GpoName)
        $shown = @($sorted | Select-Object -First $MaxFinding)
        $rows = [System.Collections.Generic.List[object]]::new()
        $colors = [System.Collections.Generic.List[string]]::new()
        foreach ($f in $shown) {
            $rows.Add(@($f.Code, $f.GpoName, $(if ($findingText.ContainsKey($f.Code)) { $findingText[$f.Code] } else { $f.Finding })))
            $colors.Add($(switch ($f.Code) {
                        'CpasswordFound' { 'Red' } 'ReportFailed' { 'Red' } 'EmptyLinked' { 'Red' } 'NoAuthenticatedUsersRead' { 'Red' }
                        'Unlinked' { 'Gray' } 'Empty' { 'Gray' } 'NoComment' { 'Gray' } 'Stale' { 'Gray' } 'SettingsNotShown' { 'Cyan' } 'ForeignDomainEdit' { 'Cyan' } default { 'Yellow' }
                    }))
        }
        Write-ConsoleTable -Column 'Code', 'GPO', 'Finding' -Row $rows.ToArray() -RowColor $colors.ToArray()
        if ($sorted.Count -gt $shown.Count) {
            Write-ConsoleLine ('  ... and {0} more in Findings.csv' -f ($sorted.Count - $shown.Count)) 'DarkGray'
        }
    }

    $index = Join-Path $run.Path 'index.html'
    if (Test-Path -LiteralPath $index) {
        Write-ConsoleLine ''
        Write-ConsoleLine ('  Report: {0}' -f $index) 'Cyan'
    }
    Write-ConsoleLine ''
}

function Show-GPORunComparison {
    <#
    .SYNOPSIS
        Prints the changes between two documentation runs to the console (plain ASCII, colored).
    .DESCRIPTION
        Takes the result of Compare-GPODocumentation. Compare-GPODocumentation calls it unless -Quiet is used.
        Markers: [ADD ] added, [DEL ] removed, [CHG ] changed.
    .PARAMETER Result
        Output of Compare-GPODocumentation.
    .PARAMETER ReferenceLabel
        Label of the earlier run in the title box.
    .PARAMETER DifferenceLabel
        Label of the newer run in the title box.
    .PARAMETER MaxItem
        Maximum number of lines listed per area.
    .EXAMPLE
        $changes = Compare-GPODocumentation -DomainPath D:\Docs\customer.local -Quiet
        Show-GPORunComparison -Result $changes
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Result,

        [string]$ReferenceLabel = 'earlier run',
        [string]$DifferenceLabel = 'newer run',

        [ValidateRange(1, 1000)]
        [int]$MaxItem = 25
    )

    $version = $ExecutionContext.SessionState.Module.Version
    Write-ConsoleBox -Title ('GPODocumentation {0} - Changes between two assessments' -f $version) `
        -Line @(('Reference:  {0}' -f $ReferenceLabel), ('Comparison: {0}' -f $DifferenceLabel))
    if ($Result.Count -eq 0) {
        Write-ConsoleLine ''
        Write-ConsoleStatus -Status OK -Message 'No changes between the two assessments'
        Write-ConsoleLine ''
        return
    }

    $areas = [ordered]@{ GPO = 'GPOs'; Link = 'Links'; LinkTarget = 'Link targets (OUs, sites)'; Inheritance = 'Block Inheritance'; Setting = 'Settings' }
    $rows = [System.Collections.Generic.List[object]]::new()
    foreach ($area in $areas.Keys) {
        $items = @($Result | Where-Object { $_.Area -eq $area })
        if ($items.Count -eq 0) { continue }
        $rows.Add(@($areas[$area], @($items | Where-Object { $_.Change -eq 'Added' }).Count, @($items | Where-Object { $_.Change -eq 'Removed' }).Count,
                @($items | Where-Object { $_.Change -eq 'Changed' }).Count))
    }
    Write-ConsoleSection 'Overview'
    Write-ConsoleTable -Column 'Area', 'Added', 'Removed', 'Changed' -Row $rows.ToArray()

    $marker = @{ Added = 'ADD'; Removed = 'DEL'; Changed = 'CHG' }
    foreach ($area in $areas.Keys) {
        $items = @($Result | Where-Object { $_.Area -eq $area })
        if ($items.Count -eq 0) { continue }
        Write-ConsoleSection ('{0} ({1})' -f $areas[$area], $items.Count)
        foreach ($item in ($items | Select-Object -First $MaxItem)) {
            $message = switch ($area) {
                'GPO' { '{0} - {1}' -f $item.GpoName, $item.Item }
                'Link' { '{0} @ {1} - {2}' -f $item.GpoName, $item.Target, $item.Item }
                'Setting' { '{0} / {1}: {2}' -f $item.GpoName, $item.Scope, $item.Item }
                default { '{0} - {1}' -f $item.Target, $item.Item }
            }
            $detail = switch ($item.Change) {
                'Added' { [string]$item.NewValue }
                'Removed' { [string]$item.OldValue }
                default { if ($item.OldValue -or $item.NewValue) { '{0} -> {1}' -f $item.OldValue, $item.NewValue } else { '' } }
            }
            Write-ConsoleStatus -Status $marker[$item.Change] -Message $message -Detail $detail
        }
        if ($items.Count -gt $MaxItem) {
            Write-ConsoleLine ('       ... and {0} more (see the CSV/HTML report)' -f ($items.Count - $MaxItem)) 'DarkGray'
        }
    }
    Write-ConsoleLine ''
}

function Show-GPOSettingComparison {
    <#
    .SYNOPSIS
        Prints the result of Compare-GPO or Compare-GroupPolicySettings to the console (plain ASCII, colored).
    .DESCRIPTION
        Takes the differences of two GPOs or of the applied GPOs of two servers and shows an overview and a table of
        the details. Compare-GPO and Compare-GroupPolicySettings call it unless -Quiet is used; the colors are skipped
        when the NO_COLOR environment variable is set.
    .PARAMETER Result
        Output of Compare-GPO, Compare-GroupPolicySettings or Compare-GPOReportFile.
    .PARAMETER ReferenceLabel
        Label of the reference in the title box.
    .PARAMETER DifferenceLabel
        Label of the compared object in the title box.
    .PARAMETER MaxItem
        Maximum number of rows in the detail table.
    .EXAMPLE
        Show-GPOSettingComparison -Result (Compare-GPO -ReferenceName A -DifferenceName B -Quiet) -ReferenceLabel A -DifferenceLabel B
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Result,

        [string]$ReferenceLabel = 'reference',
        [string]$DifferenceLabel = 'comparison',

        [ValidateRange(1, 1000)]
        [int]$MaxItem = 30
    )

    $version = $ExecutionContext.SessionState.Module.Version
    Write-ConsoleBox -Title ('GPODocumentation {0} - Comparison' -f $version) `
        -Line @(('Reference:  {0}' -f $ReferenceLabel), ('Comparison: {0}' -f $DifferenceLabel))
    if ($Result.Count -eq 0) {
        Write-ConsoleLine ''
        Write-ConsoleStatus -Status OK -Message 'No differences found'
        Write-ConsoleLine ''
        return
    }

    $onlyReference = @($Result | Where-Object { $_.Status -eq 'OnlyInReference' }).Count
    $onlyDifference = @($Result | Where-Object { $_.Status -eq 'OnlyInDifference' }).Count
    $different = @($Result | Where-Object { $_.Status -eq 'Different' }).Count
    Write-ConsoleSection 'Overview'
    Write-ConsoleStatus -Status DEL -Message ('{0} setting(s) only in the reference' -f $onlyReference)
    Write-ConsoleStatus -Status ADD -Message ('{0} setting(s) only in the comparison' -f $onlyDifference)
    Write-ConsoleStatus -Status CHG -Message ('{0} setting(s) with different values' -f $different)

    $shown = @($Result | Select-Object -First $MaxItem)
    $label = @{ OnlyInReference = 'only ref'; OnlyInDifference = 'only cmp'; Different = 'differs' }
    $color = @{ OnlyInReference = 'Red'; OnlyInDifference = 'Green'; Different = 'Yellow'; Equal = 'Gray' }
    $rows = [System.Collections.Generic.List[object]]::new()
    $colors = [System.Collections.Generic.List[string]]::new()
    foreach ($r in $shown) {
        $statusText = if ($label.ContainsKey($r.Status)) { $label[$r.Status] } else { 'equal' }
        $rows.Add(@($statusText, ('{0} / {1}' -f $r.Scope, $r.Category), $r.Setting, $r.ReferenceValue, $r.DifferenceValue))
        $colors.Add($color[$r.Status])
    }
    Write-ConsoleSection 'Details'
    Write-ConsoleTable -Column 'Status', 'Scope / Category', 'Setting', 'Reference', 'Comparison' -Row $rows.ToArray() -RowColor $colors.ToArray()
    if ($Result.Count -gt $shown.Count) {
        Write-ConsoleLine ('  ... and {0} more (see the CSV/HTML report)' -f ($Result.Count - $shown.Count)) 'DarkGray'
    }
    Write-ConsoleLine ''
}

#endregion

#region Notifications (webhooks and ticket systems)

# Findings that are reported as critical (severity "critical") by Send-GPODocumentationNotification.
$script:CriticalFindingCode = @('CpasswordFound', 'NonAdminEdit', 'NoAuthenticatedUsersRead', 'UnknownTrustee')

function Get-GPONotificationState {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param([Parameter(Mandatory)][string]$Path)

    $state = @{}
    if (Test-Path -LiteralPath $Path) {
        try {
            $json = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json
            foreach ($property in $json.PSObject.Properties) { $state[$property.Name] = [string]$property.Value }
        } catch {
            Write-Warning "Notification state '$Path' is unreadable and is ignored: $($_.Exception.Message)"
        }
    }
    $state
}

function New-GPONotice {
    <#
    .SYNOPSIS
        Decides whether a documentation result is worth a notification and builds the message content.
    .DESCRIPTION
        Returns nothing when there is nothing to report. Findings that were already reported (state in $Notified) are
        left out unless -Repeat is set, so a nightly run does not create the same ticket again and again.
    .PARAMETER Result
        Output of New-GPODocumentation.
    .PARAMETER NotifyOn
        Changes, CriticalFindings, Findings or Always.
    .PARAMETER CriticalFinding
        Finding codes that count as critical.
    .PARAMETER Notified
        Hashtable of already reported findings (key GpoId|Code).
    .PARAMETER Repeat
        Report findings again although they were reported before.
    .PARAMETER MaxItem
        Maximum number of changes and of findings listed in the text.
    .OUTPUTS
        System.Management.Automation.PSCustomObject
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][object]$Result,
        [string[]]$NotifyOn = @('Changes', 'CriticalFindings'),
        [string[]]$CriticalFinding = $script:CriticalFindingCode,
        [AllowNull()][hashtable]$Notified,
        [switch]$Repeat,
        [ValidateRange(1, 200)][int]$MaxItem = 20
    )

    if (-not $Notified) { $Notified = @{} }
    $always = $NotifyOn -contains 'Always'
    $value = { param($o, $name) if ($o.PSObject.Properties[$name]) { [string]$o.$name } else { '' } }

    $changes = @(if ($Result.PSObject.Properties['Changes'] -and $Result.Changes) { @($Result.Changes) | Where-Object { $_.Type -ne 'Initial' } })
    $allFindings = @(if ($Result.PSObject.Properties['Findings'] -and $Result.Findings) { @($Result.Findings) })
    $candidate = @(if ($NotifyOn -contains 'Findings' -or $always) { $allFindings }
        elseif ($NotifyOn -contains 'CriticalFindings') { $allFindings | Where-Object { $_.Code -in $CriticalFinding } })
    $newFinding = @($candidate | Where-Object { $Repeat -or -not $Notified.ContainsKey(('{0}|{1}' -f $_.GpoId, $_.Code)) })
    $reportChange = @(if ($NotifyOn -contains 'Changes' -or $always) { $changes })
    if ($reportChange.Count -eq 0 -and $newFinding.Count -eq 0 -and -not $always) { return }

    $criticalCount = @($newFinding | Where-Object { $_.Code -in $CriticalFinding }).Count
    $severity = if ($criticalCount -gt 0) { 'critical' } elseif ($newFinding.Count -gt 0 -or $reportChange.Count -gt 0) { 'warning' } else { 'info' }
    $parts = @(
        if ($reportChange.Count -gt 0) { '{0} change(s)' -f $reportChange.Count }
        if ($newFinding.Count -gt 0) { '{0} new finding(s)' -f $newFinding.Count + $(if ($criticalCount -gt 0) { " ($criticalCount critical)" } else { '' }) }
    )
    if ($parts.Count -eq 0) { $parts = @('no changes') }
    $title = 'GPO documentation {0}: {1}' -f $Result.Domain, ($parts -join ', ')

    $lines = [System.Collections.Generic.List[string]]::new()
    $forest = & $value $Result 'Forest'
    $dc = & $value $Result 'DomainController'
    $lines.Add(('Domain: {0}{1}' -f $Result.Domain, $(if ($forest) { " (forest $forest)" } else { '' })))
    $lines.Add(('Run: {0}{1}' -f (Split-Path -Path ([string]$Result.RunPath) -Leaf), $(if ($dc) { " via $dc" } else { '' })))
    $lines.Add(('GPOs: {0}, findings: {1}' -f $Result.GpoCount, $Result.FindingCount))
    if ($reportChange.Count -gt 0) {
        $lines.Add('')
        $lines.Add('Changes:')
        foreach ($c in ($reportChange | Select-Object -First $MaxItem)) {
            $origin = @(foreach ($name in 'ChangedAt', 'ChangedOnDc', 'ChangedBy') { $text = & $value $c $name; if ($text) { $text } }) -join ' / '
            $line = '- {0} {1}: {2}' -f (& $value $c 'Date'), (& $value $c 'Type'), (& $value $c 'GpoName')
            foreach ($extra in (& $value $c 'Target'), (& $value $c 'Detail')) { if ($extra) { $line += ' - ' + $extra } }
            if ($origin) { $line += " [$origin]" }
            $lines.Add($line)
        }
        if ($reportChange.Count -gt $MaxItem) { $lines.Add('... and {0} more (see ChangeLog.csv)' -f ($reportChange.Count - $MaxItem)) }
    }
    if ($newFinding.Count -gt 0) {
        $lines.Add('')
        $lines.Add('New findings:')
        foreach ($f in ($newFinding | Select-Object -First $MaxItem)) {
            $lines.Add(('- {0}: {1} - {2}' -f $f.Code, $f.GpoName, $f.Finding))
        }
        if ($newFinding.Count -gt $MaxItem) { $lines.Add('... and {0} more (see Findings.csv)' -f ($newFinding.Count - $MaxItem)) }
    }
    $lines.Add('')
    $lines.Add('Report: {0}' -f (& $value $Result 'IndexPath'))

    [pscustomobject]@{
        Title            = $title
        Severity         = $severity
        Domain           = [string]$Result.Domain
        Forest           = $forest
        DomainController = $dc
        Run              = Split-Path -Path ([string]$Result.RunPath) -Leaf
        RunPath          = & $value $Result 'RunPath'
        IndexPath        = & $value $Result 'IndexPath'
        Generated        = (Get-Date).ToString('o')
        DurationSeconds  = $(if ($Result.PSObject.Properties['DurationSeconds']) { $Result.DurationSeconds } else { $null })
        GpoCount         = $Result.GpoCount
        ChangeCount      = $reportChange.Count
        FindingCount     = $newFinding.Count
        Lines            = $lines.ToArray()
        Text             = ($lines -join "`n")
        Changes          = @($reportChange | Select-Object -First 500)
        Findings         = @($newFinding | Select-Object -First 500)
        NewFindingKey    = @($newFinding | ForEach-Object { '{0}|{1}' -f $_.GpoId, $_.Code })
    }
}

function New-GPONotificationPayload {
    <#
    .SYNOPSIS
        Builds the request body for a webhook or ticket system from a notice (New-GPONotice).
    .PARAMETER Notice
        Output of New-GPONotice.
    .PARAMETER Format
        Generic, Teams, Slack, ServiceNow, Jira, PagerDuty, Opsgenie or Splunk.
    .PARAMETER Option
        Format specific settings: ServiceNow (any table field, e.g. assignment_group, category), Jira (ProjectKey,
        IssueType, Labels, Priority), PagerDuty (RoutingKey, Severity), Opsgenie (Priority, Tags, Responders, Alias),
        Splunk (Index, SourceType).
    .OUTPUTS
        System.Collections.Specialized.OrderedDictionary
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter(Mandatory)][object]$Notice,
        [Parameter(Mandatory)][ValidateSet('Generic', 'Teams', 'Slack', 'ServiceNow', 'Jira', 'PagerDuty', 'Opsgenie', 'Splunk')][string]$Format,
        [hashtable]$Option = @{}
    )

    $limit = { param($text, $length) if ($text.Length -gt $length) { $text.Substring(0, $length - 3) + '...' } else { $text } }
    $generic = [ordered]@{
        tool             = 'GPODocumentation'
        version          = [string]$ExecutionContext.SessionState.Module.Version
        severity         = $Notice.Severity
        title            = $Notice.Title
        domain           = $Notice.Domain
        forest           = $Notice.Forest
        domainController = $Notice.DomainController
        run              = $Notice.Run
        generated        = $Notice.Generated
        reportPath       = $Notice.IndexPath
        durationSeconds  = $Notice.DurationSeconds
        gpoCount         = $Notice.GpoCount
        changes          = @($Notice.Changes | ForEach-Object {
                [ordered]@{
                    date = $_.Date; type = $_.Type; gpo = $_.GpoName; gpoId = $_.GpoId; target = $_.Target; detail = $_.Detail
                    changedAt = $(if ($_.PSObject.Properties['ChangedAt']) { $_.ChangedAt } else { '' })
                    changedOnDc = $(if ($_.PSObject.Properties['ChangedOnDc']) { $_.ChangedOnDc } else { '' })
                    changedBy = $(if ($_.PSObject.Properties['ChangedBy']) { $_.ChangedBy } else { '' })
                }
            })
        findings         = @($Notice.Findings | ForEach-Object { [ordered]@{ code = $_.Code; gpo = $_.GpoName; gpoId = $_.GpoId; finding = $_.Finding } })
    }
    # Strict mode throws for a missing key on a hashtable, so the known options are normalized once.
    $opt = [pscustomobject]@{
        SourceType = $null; Index = $null; ProjectKey = $null; Labels = $null; IssueType = $null; Priority = $null
        RoutingKey = $null; Severity = $null; Alias = $null; Tags = $null; Responders = $null
    }
    if ($Option) { foreach ($key in $Option.Keys) { if ($opt.PSObject.Properties[[string]$key]) { $opt.([string]$key) = $Option[$key] } } }

    switch ($Format) {
        'Generic' { $generic }
        'Splunk' {
            $body = [ordered]@{
                time       = [math]::Round(([datetimeoffset]::Now).ToUnixTimeSeconds())
                host       = $env:COMPUTERNAME
                source     = 'GPODocumentation'
                sourcetype = $(if ($opt.SourceType) { [string]$opt.SourceType } else { '_json' })
            }
            if ($opt.Index) { $body.index = [string]$opt.Index }
            $body.event = $generic
            $body
        }
        'Slack' {
            $escape = { param($t) $t.Replace('&', '&amp;').Replace('<', '&lt;').Replace('>', '&gt;') }
            [ordered]@{ text = (& $limit ('*{0}*' -f (& $escape $Notice.Title)) 3000) + "`n" + (& $limit (& $escape ($Notice.Lines -join "`n")) 35000) }
        }
        'Teams' {
            $facts = @(
                [ordered]@{ title = 'Domain'; value = $Notice.Domain }
                [ordered]@{ title = 'Run'; value = $Notice.Run }
                [ordered]@{ title = 'Changes'; value = [string]$Notice.ChangeCount }
                [ordered]@{ title = 'New findings'; value = [string]$Notice.FindingCount }
            )
            $color = switch ($Notice.Severity) { 'critical' { 'Attention' } 'warning' { 'Warning' } default { 'Good' } }
            $card = [ordered]@{
                '$schema' = 'http://adaptivecards.io/schemas/adaptive-card.json'
                type      = 'AdaptiveCard'
                version   = '1.4'
                msteams   = [ordered]@{ width = 'Full' }
                body      = @(
                    [ordered]@{ type = 'TextBlock'; text = $Notice.Title; weight = 'Bolder'; size = 'Medium'; wrap = $true; color = $color }
                    [ordered]@{ type = 'FactSet'; facts = $facts }
                    [ordered]@{ type = 'TextBlock'; text = (& $limit (($Notice.Lines | Select-Object -Skip 3) -join "`n`n") 20000); wrap = $true }
                )
            }
            [ordered]@{
                type        = 'message'
                attachments = @([ordered]@{ contentType = 'application/vnd.microsoft.card.adaptive'; contentUrl = $null; content = $card })
            }
        }
        'ServiceNow' {
            $level = switch ($Notice.Severity) { 'critical' { '1' } 'warning' { '2' } default { '3' } }
            $body = [ordered]@{
                short_description = & $limit $Notice.Title 160
                description       = & $limit $Notice.Text 4000
                urgency           = $level
                impact            = $level
            }
            if ($Option) { foreach ($key in $Option.Keys) { $body[[string]$key] = $Option[$key] } }
            $body
        }
        'Jira' {
            if (-not $opt.ProjectKey) { throw "Format Jira needs -Option @{ ProjectKey = 'ABC' } (and optionally IssueType, Labels, Priority)." }
            $labels = if ($opt.Labels) { @($opt.Labels) } else { @('gpo-documentation') }
            $fields = [ordered]@{
                project     = [ordered]@{ key = [string]$opt.ProjectKey }
                summary     = & $limit $Notice.Title 250
                description = & $limit $Notice.Text 30000
                issuetype   = [ordered]@{ name = $(if ($opt.IssueType) { [string]$opt.IssueType } else { 'Task' }) }
                labels      = $labels
            }
            if ($opt.Priority) { $fields.priority = [ordered]@{ name = [string]$opt.Priority } }
            [ordered]@{ fields = $fields }
        }
        'PagerDuty' {
            if (-not $opt.RoutingKey) { throw "Format PagerDuty needs -Option @{ RoutingKey = '<Events API v2 integration key>' } (and optionally Severity)." }
            $severity = if ($opt.Severity) { [string]$opt.Severity } else { switch ($Notice.Severity) { 'critical' { 'critical' } 'warning' { 'warning' } default { 'info' } } }
            [ordered]@{
                routing_key  = [string]$opt.RoutingKey
                event_action = 'trigger'
                dedup_key    = 'gpodoc-{0}-{1}' -f $Notice.Domain, $Notice.Run
                payload      = [ordered]@{
                    summary        = & $limit $Notice.Title 1024
                    source         = $(if ($Notice.DomainController) { $Notice.DomainController } else { $Notice.Domain })
                    severity       = $severity
                    component      = 'Group Policy'
                    group          = $Notice.Domain
                    class          = 'GPO documentation'
                    custom_details = $generic
                }
            }
        }
        'Opsgenie' {
            $priority = if ($opt.Priority) { [string]$opt.Priority } else { switch ($Notice.Severity) { 'critical' { 'P1' } 'warning' { 'P3' } default { 'P5' } } }
            $body = [ordered]@{
                message     = & $limit $Notice.Title 130
                alias       = $(if ($opt.Alias) { [string]$opt.Alias } else { 'gpodoc-{0}-{1}' -f $Notice.Domain, $Notice.Run })
                description = & $limit $Notice.Text 15000
                priority    = $priority
                tags        = $(if ($opt.Tags) { @($opt.Tags) } else { @('GPO', 'ActiveDirectory') })
                source      = 'GPODocumentation'
                details     = [ordered]@{ domain = $Notice.Domain; run = $Notice.Run; report = $Notice.IndexPath }
            }
            if ($opt.Responders) { $body.responders = @($opt.Responders) }
            $body
        }
    }
}

function Send-GPODocumentationNotification {
    <#
    .SYNOPSIS
        Sends a notification about a documentation run to a webhook or ticket system (Teams, Slack, ServiceNow, Jira,
        PagerDuty, Opsgenie, Splunk or any JSON endpoint).
    .DESCRIPTION
        Takes the result object of New-GPODocumentation. Nothing is sent when there is nothing to report: by default
        only when the run found changes (change log) or NEW critical findings (CpasswordFound, NonAdminEdit,
        NoAuthenticatedUsersRead, UnknownTrustee). Findings that were already reported to the same destination are not
        reported again (state file Notifications-<hash>.json in the State folder of the domain), so a nightly run does
        not open the same ticket every night; -Repeat disables this.
        The URI usually contains a secret. It is never written to a file or shown in messages (only the host name),
        and tokens in -Header, -Credential and -Option (PagerDuty routing key) are masked in the returned Payload.
        A failed send is a non-terminating error (use -ErrorAction Stop to fail a scheduled task), it never changes the
        documentation that was already written. Server errors and HTTP 429 are retried.
    .PARAMETER Result
        Output of New-GPODocumentation (pipeline).
    .PARAMETER Uri
        https URL of the webhook or API endpoint.
    .PARAMETER Format
        Generic (default, full JSON), Teams (Adaptive Card for a Workflows webhook), Slack, ServiceNow (Table API),
        Jira (REST API v2 issue), PagerDuty (Events API v2), Opsgenie (Alert API), Splunk (HTTP Event Collector).
    .PARAMETER Header
        Additional HTTP headers, for example @{ Authorization = 'Bearer <token>' } or @{ Authorization = 'GenieKey <key>' }.
    .PARAMETER Credential
        User and password (or user and API token) sent as HTTP Basic authentication, for example ServiceNow or Jira Cloud.
    .PARAMETER Option
        Format specific settings, see the README: Jira ProjectKey/IssueType/Labels/Priority, PagerDuty RoutingKey/Severity,
        ServiceNow table fields (assignment_group, category, ...), Opsgenie Priority/Tags/Responders, Splunk Index/SourceType.
    .PARAMETER NotifyOn
        Changes, CriticalFindings, Findings or Always (default: Changes and CriticalFindings).
    .PARAMETER CriticalFinding
        Finding codes that count as critical.
    .PARAMETER Repeat
        Report findings again although they were reported before.
    .PARAMETER AllowHttp
        Allow a plain http URL (test systems only).
    .PARAMETER StatePath
        Folder for the memory of reported findings. Default: the State folder next to the run folder. The batch mode
        uses one folder per target so that the memory does not depend on the run folder.
    .PARAMETER MaxItem
        Maximum number of changes and of findings listed in the message text.
    .PARAMETER RetryCount
        Number of retries after a network error, HTTP 429 or a 5xx answer (default 2).
    .PARAMETER RetryDelaySeconds
        Wait before a retry (multiplied by the attempt number).
    .PARAMETER TimeoutSeconds
        Timeout of one request.
    .EXAMPLE
        New-GPODocumentation -OutputPath D:\Docs | Send-GPODocumentationNotification -Uri $teamsUri -Format Teams
    .EXAMPLE
        $result | Send-GPODocumentationNotification -Uri 'https://dev12345.service-now.com/api/now/table/incident' `
            -Format ServiceNow -Credential $snowCredential -Option @{ assignment_group = 'Windows Server'; category = 'Software' }
    .OUTPUTS
        System.Management.Automation.PSCustomObject with Sent, Reason, Severity, Title, Format, Payload and Response.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory, ValueFromPipeline)]
        [ValidateScript({
                if ($_.PSObject.Properties['RunPath'] -and $_.PSObject.Properties['Domain'] -and $_.PSObject.Properties['Findings']) { $true }
                else { throw 'Pass the result object of New-GPODocumentation.' }
            })]
        [object]$Result,

        [Parameter(Mandatory)]
        [string]$Uri,

        [ValidateSet('Generic', 'Teams', 'Slack', 'ServiceNow', 'Jira', 'PagerDuty', 'Opsgenie', 'Splunk')]
        [string]$Format = 'Generic',

        [hashtable]$Header = @{},
        [pscredential]$Credential,
        [hashtable]$Option = @{},

        [ValidateSet('Changes', 'CriticalFindings', 'Findings', 'Always')]
        [string[]]$NotifyOn = @('Changes', 'CriticalFindings'),

        [string[]]$CriticalFinding = $script:CriticalFindingCode,
        [switch]$Repeat,
        [switch]$AllowHttp,

        [string]$StatePath,

        [ValidateRange(1, 200)]
        [int]$MaxItem = 20,

        [ValidateRange(0, 5)]
        [int]$RetryCount = 2,

        [ValidateRange(0, 120)]
        [int]$RetryDelaySeconds = 3,

        [ValidateRange(5, 300)]
        [int]$TimeoutSeconds = 30
    )

    process {
        $parsed = $null
        if (-not [uri]::TryCreate($Uri, [System.UriKind]::Absolute, [ref]$parsed) -or $parsed.Scheme -notin 'https', 'http') {
            throw 'The webhook URI is not a valid absolute http(s) URL.'
        }
        if ($parsed.Scheme -eq 'http' -and -not $AllowHttp) {
            throw 'The webhook URI uses http. Secrets would be sent unencrypted; use https (or -AllowHttp for a test system).'
        }
        $destination = $parsed.Host
        $stateFile = $null
        $notified = @{}
        $runFolder = [string]$Result.RunPath
        $stateFolder = $null
        if ($StatePath) {
            $stateFolder = $StatePath
        } elseif ($runFolder -and (Test-Path -LiteralPath (Split-Path -Path $runFolder -Parent))) {
            $stateFolder = Join-Path (Split-Path -Path $runFolder -Parent) 'State'
        }
        if ($stateFolder) {
            $hash = [System.BitConverter]::ToString([System.Security.Cryptography.SHA256]::Create().ComputeHash([System.Text.Encoding]::UTF8.GetBytes("$Format|$Uri"))).Replace('-', '').Substring(0, 8).ToLowerInvariant()
            $stateFile = Join-Path $stateFolder "Notifications-$hash.json"
            if (-not $Repeat) { $notified = Get-GPONotificationState -Path $stateFile }
        }

        $notice = New-GPONotice -Result $Result -NotifyOn $NotifyOn -CriticalFinding $CriticalFinding -Notified $notified -Repeat:$Repeat -MaxItem $MaxItem
        $currentKey = @(@($Result.Findings) | ForEach-Object { '{0}|{1}' -f $_.GpoId, $_.Code })
        $saveState = {
            param($sentKey)
            if (-not $stateFile) { return }
            $keep = [ordered]@{}
            foreach ($key in $notified.Keys) { if ($currentKey -contains $key) { $keep[$key] = $notified[$key] } }
            foreach ($key in $sentKey) { if (-not $keep.Contains($key)) { $keep[$key] = (Get-Date).ToString('o') } }
            $null = New-Item -ItemType Directory -Path (Split-Path -Path $stateFile -Parent) -Force
            Write-Utf8File -Path $stateFile -Content ($keep | ConvertTo-Json)
        }
        if (-not $notice) {
            if (-not $WhatIfPreference) { & $saveState @() }
            return [pscustomobject]@{ Sent = $false; Reason = 'nothing to report'; Format = $Format; Severity = $null; Title = $null; Payload = $null; Response = $null }
        }

        $payload = New-GPONotificationPayload -Notice $notice -Format $Format -Option $Option
        $display = [ordered]@{}
        foreach ($key in $payload.Keys) { $display[$key] = $payload[$key] }
        if ($display.Contains('routing_key')) { $display['routing_key'] = '***' }
        $json = $payload | ConvertTo-Json -Depth 10 -Compress
        $displayJson = $display | ConvertTo-Json -Depth 10 -Compress
        $outcome = [pscustomobject]@{ Sent = $false; Reason = $null; Format = $Format; Severity = $notice.Severity; Title = $notice.Title; Payload = $displayJson; Response = $null }

        if (-not $PSCmdlet.ShouldProcess($destination, "Send $Format notification: $($notice.Title)")) {
            $outcome.Reason = 'not sent (WhatIf)'
            return $outcome
        }

        $headers = @{}
        foreach ($key in $Header.Keys) { $headers[[string]$key] = [string]$Header[$key] }
        if ($Credential -and -not $headers.ContainsKey('Authorization')) {
            $network = $Credential.GetNetworkCredential()
            $headers['Authorization'] = 'Basic ' + [Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes(('{0}:{1}' -f $network.UserName, $network.Password)))
        }
        if (-not $headers.ContainsKey('Accept')) { $headers['Accept'] = 'application/json' }
        # Windows PowerShell 5.1 negotiates TLS 1.0 by default, most services require TLS 1.2.
        if ($PSVersionTable.PSVersion.Major -lt 6) {
            [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor [System.Net.SecurityProtocolType]::Tls12
        }
        $body = [System.Text.Encoding]::UTF8.GetBytes($json)

        $lastError = $null
        for ($attempt = 0; $attempt -le $RetryCount; $attempt++) {
            if ($attempt -gt 0 -and $RetryDelaySeconds -gt 0) { Start-Sleep -Seconds ($RetryDelaySeconds * $attempt) }
            try {
                $outcome.Response = Invoke-RestMethod -Method Post -Uri $Uri -Body $body -ContentType 'application/json; charset=utf-8' `
                    -Headers $headers -TimeoutSec $TimeoutSeconds -ErrorAction Stop
                $outcome.Sent = $true
                $outcome.Reason = if ($attempt -gt 0) { "sent after $attempt retry(ies)" } else { 'sent' }
                $lastError = $null
                break
            } catch {
                $status = $null
                try { $status = [int]$_.Exception.Response.StatusCode } catch { Write-Verbose 'No HTTP status in the error.' }
                $lastError = ($_.Exception.Message).Replace($Uri, "<webhook $destination>")
                # The raw error can contain the URL (and with it the secret), so it is not left in $Error.
                try {
                    for ($i = [math]::Min(4, $global:Error.Count - 1); $i -ge 0; $i--) {
                        if ("$($global:Error[$i].Exception.Message)".Contains($Uri)) { $global:Error.RemoveAt($i) }
                    }
                } catch { Write-Verbose 'The error list could not be cleaned.' }
                Write-Verbose "Notification attempt $($attempt + 1) to $destination failed: $lastError"
                if ($status -and $status -ne 429 -and $status -lt 500) { break }
            }
        }
        if ($outcome.Sent) {
            & $saveState $notice.NewFindingKey
        } else {
            $outcome.Reason = "failed: $lastError"
            Write-Error "Notification to $destination failed: $lastError"
        }
        $outcome
    }
}

#endregion

#region Batch operation (several domains from one admin host)

function ConvertTo-GPOHashtable {
    # JSON objects become ordered hashtables, arrays stay arrays (ConvertFrom-Json -AsHashtable does not exist in Windows PowerShell 5.1).
    [CmdletBinding()]
    param([AllowNull()]$InputObject)

    if ($null -eq $InputObject) { return $null }
    if ($InputObject -is [System.Management.Automation.PSCustomObject]) {
        $table = [ordered]@{}
        foreach ($property in $InputObject.PSObject.Properties) { $table[$property.Name] = ConvertTo-GPOHashtable -InputObject $property.Value }
        return $table
    }
    if ($InputObject -is [System.Collections.IEnumerable] -and $InputObject -isnot [string]) {
        return , @($InputObject | ForEach-Object { ConvertTo-GPOHashtable -InputObject $_ })
    }
    $InputObject
}

function Resolve-GPOBatchReference {
    <#
    .SYNOPSIS
        Resolves a secret reference of the batch configuration (a password, URL, token or credential is never stored in the file).
    .DESCRIPTION
        A reference is a JSON object with exactly one of: secret (name in a Microsoft.PowerShell.SecretManagement vault,
        optional vault), clixml (path of an Export-Clixml file, protected by DPAPI for the account and computer that
        created it) or env (environment variable, only for strings). A plain string is a literal value (not for credentials).
    .PARAMETER Reference
        String or dictionary.
    .PARAMETER As
        String or Credential.
    .OUTPUTS
        System.String or System.Management.Automation.PSCredential
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][AllowNull()]$Reference,
        [ValidateSet('String', 'Credential')][string]$As = 'String'
    )

    if ($Reference -is [string]) {
        if ($As -eq 'Credential') { throw 'A credential must be a reference (secret or clixml), not a literal value.' }
        return $Reference
    }
    if ($Reference -isnot [System.Collections.IDictionary]) { throw 'A reference must be a string or an object with secret, clixml or env.' }
    $name = $null
    foreach ($key in 'secret', 'clixml', 'env') { if ($Reference.Contains($key)) { $name = $key; break } }
    if (-not $name) { throw 'A reference needs one of: secret, clixml, env.' }

    switch ($name) {
        'env' {
            if ($As -eq 'Credential') { throw 'A credential cannot come from an environment variable, use secret or clixml.' }
            $value = [Environment]::GetEnvironmentVariable([string]$Reference['env'])
            if ([string]::IsNullOrEmpty($value)) { throw "Environment variable '$($Reference['env'])' is not set." }
            $value
        }
        'clixml' {
            $path = [Environment]::ExpandEnvironmentVariables([string]$Reference['clixml'])
            if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "Credential file '$path' not found." }
            $value = Import-Clixml -LiteralPath $path
            if ($As -eq 'Credential') {
                if ($value -isnot [pscredential]) { throw "'$path' does not contain a PSCredential (create it with Get-Credential | Export-Clixml)." }
                $value
            } elseif ($value -is [securestring]) {
                [pscredential]::new('x', $value).GetNetworkCredential().Password
            } else {
                [string]$value
            }
        }
        'secret' {
            if (-not (Get-Command -Name Get-Secret -ErrorAction SilentlyContinue)) {
                throw "Secret '$($Reference['secret'])' needs the module Microsoft.PowerShell.SecretManagement (Install-Module Microsoft.PowerShell.SecretManagement)."
            }
            $request = @{ Name = [string]$Reference['secret'] }
            if ($Reference.Contains('vault')) { $request.Vault = [string]$Reference['vault'] }
            if ($As -eq 'Credential') {
                $value = Get-Secret @request -ErrorAction Stop
                if ($value -isnot [pscredential]) { throw "Secret '$($request.Name)' is not a PSCredential." }
                $value
            } else {
                [string](Get-Secret @request -AsPlainText -ErrorAction Stop)
            }
        }
    }
}

function Read-GPOBatchConfig {
    <#
    .SYNOPSIS
        Reads and validates the JSON configuration of Invoke-GPODocumentationBatch (no AD access, no secrets are resolved).
    .PARAMETER Path
        JSON file.
    .PARAMETER OutputPath
        Overrides outputPath of the file.
    .OUTPUTS
        System.Management.Automation.PSCustomObject with OutputPath and Targets (merged settings per target).
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$Path,
        [string]$OutputPath
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw "The config file '$Path' does not exist." }
    try {
        $json = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json
    } catch {
        throw "The config file '$Path' is not valid JSON: $($_.Exception.Message)"
    }
    $config = ConvertTo-GPOHashtable -InputObject $json
    if ($config -isnot [System.Collections.IDictionary]) { throw "The config file '$Path' must contain a JSON object." }

    $switchKey = [ordered]@{
        skipBackup = 'SkipBackup'; skipSites = 'SkipSites'; skipSysvolScan = 'SkipSysvolScan'; skipRegistryPol = 'SkipRegistryPol'
        skipHtmlReports = 'SkipHtmlReports'; skipChangeOrigin = 'SkipChangeOrigin'; resolveChangedBy = 'ResolveChangedBy'
        requireComment = 'RequireComment'; benchmark = 'Benchmark'; evaluateWmiFilter = 'EvaluateWmiFilter'; benchmarkRecurse = 'BenchmarkRecurse'
    }
    $numberKey = [ordered]@{ staleAfterDays = 'StaleAfterDays'; keepRuns = 'KeepRuns'; throttleLimit = 'ThrottleLimit' }
    # Security benchmark: lists of names and single texts (paths with %ENV% are expanded); they need "benchmark": true.
    $listKey = [ordered]@{ benchmarkProfile = 'BenchmarkProfile'; benchmarkComputer = 'BenchmarkComputer'; benchmarkTargetOu = 'BenchmarkTargetOu'; catalogPath = 'CatalogPath' }
    $textKey = [ordered]@{ baselinePath = 'BaselinePath'; baselineName = 'BaselineName'; deviationFile = 'DeviationFile' }
    # Language of all generated pages (de or en); it does not need the benchmark.
    $languageKey = [ordered]@{ language = 'Language' }
    $runKey = @($switchKey.Keys) + @($numberKey.Keys) + @($listKey.Keys) + @($textKey.Keys) + @($languageKey.Keys) + 'failOnFinding'
    $notificationKey = 'enabled', 'format', 'uri', 'credential', 'headers', 'options', 'notifyOn', 'criticalFinding', 'repeat', 'maxItem', 'onFailure'
    $formats = @((Get-Command Send-GPODocumentationNotification).Parameters['Format'].Attributes | Where-Object { $_ -is [System.Management.Automation.ValidateSetAttribute] } | ForEach-Object { $_.ValidValues })
    $notifyValues = @((Get-Command Send-GPODocumentationNotification).Parameters['NotifyOn'].Attributes | Where-Object { $_ -is [System.Management.Automation.ValidateSetAttribute] } | ForEach-Object { $_.ValidValues })
    $findingCodes = @((Get-Command New-GPODocumentation).Parameters['FailOnFinding'].Attributes | Where-Object { $_ -is [System.Management.Automation.ValidateSetAttribute] } | ForEach-Object { $_.ValidValues })

    $checkKeys = {
        param($table, $allowed, $where)
        foreach ($key in $table.Keys) {
            if ($allowed -cnotcontains $key) { throw "Config: unknown setting '$key' in $where. Allowed: $($allowed -join ', ')." }
        }
    }
    $checkRun = {
        param($table, $where)
        foreach ($key in $switchKey.Keys) {
            if ($table.Contains($key) -and $table[$key] -isnot [bool]) { throw "Config: '$key' in $where must be true or false." }
        }
        foreach ($key in $numberKey.Keys) {
            if ($table.Contains($key)) {
                $number = $table[$key]
                if ($number -isnot [int] -and $number -isnot [long]) { throw "Config: '$key' in $where must be a whole number." }
            }
        }
        if ($table.Contains('keepRuns') -and -not ($table['keepRuns'] -eq 0 -or ($table['keepRuns'] -ge 2 -and $table['keepRuns'] -le 1000))) {
            throw "Config: 'keepRuns' in $where must be 0 (keep all) or between 2 and 1000."
        }
        if ($table.Contains('throttleLimit') -and ($table['throttleLimit'] -lt 1 -or $table['throttleLimit'] -gt 64)) { throw "Config: 'throttleLimit' in $where must be between 1 and 64." }
        if ($table.Contains('staleAfterDays') -and ($table['staleAfterDays'] -lt 0 -or $table['staleAfterDays'] -gt 36500)) { throw "Config: 'staleAfterDays' in $where must be between 0 and 36500." }
        if ($table.Contains('failOnFinding')) {
            foreach ($code in @($table['failOnFinding'])) {
                if ($findingCodes -notcontains $code) { throw "Config: unknown finding code '$code' in failOnFinding of $where. Allowed: $($findingCodes -join ', ')." }
            }
        }
        foreach ($key in $listKey.Keys) {
            if (-not $table.Contains($key)) { continue }
            $items = @($table[$key])
            if ($items.Count -eq 0 -or @($items | Where-Object { $_ -isnot [string] -or [string]::IsNullOrWhiteSpace($_) }).Count -gt 0) {
                throw "Config: '$key' in $where must be a non-empty list of texts."
            }
        }
        foreach ($key in @($textKey.Keys) + @($languageKey.Keys)) {
            if ($table.Contains($key) -and ($table[$key] -isnot [string] -or [string]::IsNullOrWhiteSpace($table[$key]))) { throw "Config: '$key' in $where must be a non-empty text." }
        }
    }
    $checkReference = {
        param($value, $where, $asCredential)
        if ($value -is [string]) {
            if ($asCredential) { throw "Config: '$where' must be a reference ({ ""secret"": ""name"" } or { ""clixml"": ""path"" }), not a literal value." }
            if ([string]::IsNullOrWhiteSpace($value)) { throw "Config: '$where' is empty." }
            return
        }
        if ($value -isnot [System.Collections.IDictionary]) { throw "Config: '$where' must be a string or an object with secret, clixml or env." }
        $kinds = @($value.Keys | Where-Object { $_ -in 'secret', 'clixml', 'env' })
        if ($kinds.Count -ne 1) { throw "Config: '$where' needs exactly one of secret, clixml, env." }
        & $checkKeys $value @('secret', 'vault', 'clixml', 'env') $where
        if ($asCredential -and $kinds[0] -eq 'env') { throw "Config: '$where' cannot come from an environment variable, use secret or clixml." }
    }
    $checkNotification = {
        param($table, $where)
        & $checkKeys $table $notificationKey "$where notification"
        if (-not $table.Contains('format') -or $formats -notcontains $table['format']) { throw "Config: notification of $where needs 'format', one of: $($formats -join ', ')." }
        if (-not $table.Contains('uri')) { throw "Config: notification of $where needs 'uri' (string or reference)." }
        & $checkReference $table['uri'] "uri of $where" $false
        if ($table.Contains('credential')) { & $checkReference $table['credential'] "credential of $where notification" $true }
        if ($table.Contains('headers')) {
            if ($table['headers'] -isnot [System.Collections.IDictionary]) { throw "Config: notification headers of $where must be an object (header name: value or reference)." }
            foreach ($header in $table['headers'].Keys) { & $checkReference $table['headers'][$header] "header '$header' of $where" $false }
        }
        if ($table.Contains('options') -and $table['options'] -isnot [System.Collections.IDictionary]) { throw "Config: notification options of $where must be an object." }
        if ($table.Contains('notifyOn')) {
            foreach ($value in @($table['notifyOn'])) { if ($notifyValues -notcontains $value) { throw "Config: notifyOn of $where allows: $($notifyValues -join ', ')." } }
        }
        foreach ($key in 'repeat', 'onFailure', 'enabled') { if ($table.Contains($key) -and $table[$key] -isnot [bool]) { throw "Config: '$key' of the notification of $where must be true or false." } }
        if ($table.Contains('maxItem') -and (($table['maxItem'] -isnot [int] -and $table['maxItem'] -isnot [long]) -or $table['maxItem'] -lt 1 -or $table['maxItem'] -gt 200)) { throw "Config: maxItem of $where must be between 1 and 200." }
    }

    & $checkKeys $config @('outputPath', 'defaults', 'targets') 'the file'
    $defaults = if ($config.Contains('defaults')) { $config['defaults'] } else { [ordered]@{} }
    if ($defaults -isnot [System.Collections.IDictionary]) { throw "Config: 'defaults' must be an object." }
    & $checkKeys $defaults ($runKey + 'notification') 'defaults'
    & $checkRun $defaults 'defaults'

    if (-not $config.Contains('targets') -or $config['targets'] -isnot [array] -or $config['targets'].Count -eq 0) { throw "Config: 'targets' must be a non-empty list." }
    $outputRoot = if ($OutputPath) { $OutputPath } elseif ($config.Contains('outputPath')) { [Environment]::ExpandEnvironmentVariables([string]$config['outputPath']) } else { $null }
    if (-not $outputRoot) { throw "Config: 'outputPath' is missing (or pass -OutputPath)." }

    $names = @{}
    $domains = @{}
    $targets = foreach ($entry in $config['targets']) {
        if ($entry -isnot [System.Collections.IDictionary]) { throw "Config: every entry of 'targets' must be an object." }
        & $checkKeys $entry (@('name', 'domain', 'server', 'enabled', 'credential', 'customerName', 'notification') + $runKey) 'a target'
        if (-not $entry.Contains('name') -or [string]::IsNullOrWhiteSpace([string]$entry['name'])) { throw "Config: every target needs a 'name'." }
        $name = [string]$entry['name']
        if ($name -notmatch '^[A-Za-z0-9][A-Za-z0-9 ._-]{0,60}$') { throw "Config: target name '$name' may only contain letters, digits, space, '.', '_' and '-'." }
        if ($names.ContainsKey($name.ToLowerInvariant())) { throw "Config: target name '$name' is used twice." }
        $names[$name.ToLowerInvariant()] = $true
        $domain = if ($entry.Contains('domain')) { [string]$entry['domain'] } else { $null }
        if ($domain) {
            $null = Assert-DnsHostName $domain 'domain name'
            if ($domains.ContainsKey($domain.ToLowerInvariant())) { throw "Config: domain '$domain' is configured twice (target '$name'); use one target per domain." }
            $domains[$domain.ToLowerInvariant()] = $true
        }
        $server = if ($entry.Contains('server')) { [string]$entry['server'] } else { $null }
        if ($server) { $null = Assert-DnsHostName $server 'server name' }
        if ($entry.Contains('enabled') -and $entry['enabled'] -isnot [bool]) { throw "Config: 'enabled' of target '$name' must be true or false." }
        if ($entry.Contains('credential')) { & $checkReference $entry['credential'] "credential of target '$name'" $true }
        & $checkRun $entry "target '$name'"

        $run = [ordered]@{}
        foreach ($key in $runKey) {
            if ($entry.Contains($key)) { $run[$key] = $entry[$key] } elseif ($defaults.Contains($key)) { $run[$key] = $defaults[$key] }
        }
        $parameters = @{}
        foreach ($key in $switchKey.Keys) { if ($run.Contains($key) -and $run[$key]) { $parameters[$switchKey[$key]] = $true } }
        foreach ($key in $numberKey.Keys) { if ($run.Contains($key)) { $parameters[$numberKey[$key]] = [int]$run[$key] } }
        foreach ($key in $listKey.Keys) { if ($run.Contains($key)) { $parameters[$listKey[$key]] = @($run[$key] | ForEach-Object { [Environment]::ExpandEnvironmentVariables([string]$_) }) } }
        foreach ($key in $textKey.Keys) { if ($run.Contains($key)) { $parameters[$textKey[$key]] = [Environment]::ExpandEnvironmentVariables([string]$run[$key]) } }
        foreach ($key in $languageKey.Keys) { if ($run.Contains($key)) { $parameters[$languageKey[$key]] = [string]$run[$key] } }
        if (-not $parameters.ContainsKey('Benchmark')) {
            if ($run.Contains('benchmark')) {
                # "benchmark": false switches it off for this target, even when the defaults carry profile, baseline or deviation settings.
                foreach ($dropped in 'BenchmarkProfile', 'BenchmarkComputer', 'BenchmarkTargetOu', 'BenchmarkRecurse', 'BaselinePath', 'BaselineName', 'CatalogPath', 'DeviationFile', 'EvaluateWmiFilter') { $parameters.Remove($dropped) }
            } else {
                $orphan = @(@($listKey.Keys) + @($textKey.Keys) + 'evaluateWmiFilter' + 'benchmarkRecurse' | Where-Object { $run.Contains($_) })
                if ($orphan.Count -gt 0) { throw "Config: target '$name' sets $($orphan -join ', ') but not 'benchmark': true." }
            }
        }
        foreach ($key in 'BaselinePath', 'DeviationFile') {
            if ($parameters.ContainsKey($key) -and -not (Test-Path -LiteralPath $parameters[$key])) { throw "Config: the path '$($parameters[$key])' of $key in target '$name' does not exist." }
        }
        foreach ($catalog in @($parameters['CatalogPath'])) {
            if ($catalog -and -not (Test-Path -LiteralPath $catalog)) { throw "Config: the path '$catalog' of CatalogPath in target '$name' does not exist." }
        }
        if ($parameters.ContainsKey('Language') -and $parameters['Language'] -notin 'de', 'en') { throw "Config: language of target '$name' must be 'de' or 'en'." }

        # A notification with its own 'format' or 'uri' replaces defaults.notification completely (credentials and options of
        # another system must not leak into it); otherwise single settings override the defaults. false switches it off.
        $notification = $null
        $baseNotification = if ($defaults.Contains('notification')) { $defaults['notification'] } else { $null }
        $ownNotification = if ($entry.Contains('notification')) { $entry['notification'] } else { $null }
        $disabled = ($entry.Contains('notification') -and $ownNotification -is [bool] -and -not $ownNotification)
        if ($ownNotification -is [bool] -and $ownNotification) { throw "Config: notification of target '$name' must be an object or false." }
        if (-not $disabled) {
            $merged = [ordered]@{}
            $complete = $ownNotification -is [System.Collections.IDictionary] -and ($ownNotification.Contains('uri') -or $ownNotification.Contains('format'))
            foreach ($source in $(if ($complete) { @($ownNotification) } else { @($baseNotification, $ownNotification) })) {
                if ($source -is [System.Collections.IDictionary]) { foreach ($key in $source.Keys) { $merged[$key] = $source[$key] } }
                elseif ($null -ne $source) { throw "Config: notification of '$name' must be an object." }
            }
            if ($merged.Count -gt 0 -and -not ($merged.Contains('enabled') -and -not $merged['enabled'])) {
                & $checkNotification $merged "target '$name'"
                $notification = $merged
            }
        }
        [pscustomobject]@{
            Name          = $name
            Domain        = $domain
            Server        = $server
            Enabled       = $(if ($entry.Contains('enabled')) { [bool]$entry['enabled'] } else { $true })
            Credential    = $(if ($entry.Contains('credential')) { $entry['credential'] } else { $null })
            CustomerName  = $(if ($entry.Contains('customerName')) { [string]$entry['customerName'] } else { $name })
            Parameters    = $parameters
            FailOnFinding = @(if ($run.Contains('failOnFinding')) { $run['failOnFinding'] })
            Notification  = $notification
        }
    }
    [pscustomobject]@{ Path = $Path; OutputPath = $outputRoot; Targets = @($targets) }
}

function Resolve-GPOBatchNotification {
    # Turns the notification settings of a target into the parameters of Send-GPODocumentationNotification (resolves secrets).
    [CmdletBinding()]
    [OutputType([hashtable])]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Notification)

    $parameters = @{
        Uri    = Resolve-GPOBatchReference -Reference $Notification['uri'] -As String
        Format = [string]$Notification['format']
    }
    if ($Notification.Contains('credential')) { $parameters.Credential = Resolve-GPOBatchReference -Reference $Notification['credential'] -As Credential }
    if ($Notification.Contains('headers')) {
        $headers = @{}
        foreach ($name in $Notification['headers'].Keys) { $headers[[string]$name] = Resolve-GPOBatchReference -Reference $Notification['headers'][$name] -As String }
        $parameters.Header = $headers
    }
    if ($Notification.Contains('options')) {
        $options = @{}
        foreach ($name in $Notification['options'].Keys) { $options[[string]$name] = $Notification['options'][$name] }
        $parameters.Option = $options
    }
    if ($Notification.Contains('notifyOn')) { $parameters.NotifyOn = @($Notification['notifyOn']) }
    if ($Notification.Contains('criticalFinding')) { $parameters.CriticalFinding = @($Notification['criticalFinding']) }
    if ($Notification.Contains('repeat') -and $Notification['repeat']) { $parameters.Repeat = $true }
    if ($Notification.Contains('maxItem')) { $parameters.MaxItem = [int]$Notification['maxItem'] }
    $parameters
}

function Invoke-GPODocumentationBatch {
    <#
    .SYNOPSIS
        Documents several domains and forests in one run from a JSON configuration, and reports to a ticket system.
    .DESCRIPTION
        Runs on a central admin host (with an account or credential per target domain) or locally on a member server (a
        target without credential and domain documents the domain of the computer, as the current account). Every target
        is documented with New-GPODocumentation; a failing target never stops the others. After each target the result
        is sent to the configured webhook / ticket system (Send-GPODocumentationNotification), and a failed target
        creates a "DocumentationFailed" notification, once, until it works again, so a broken nightly job is not silent.
        Passwords, tokens and URLs are never part of the file: they are references to a SecretManagement vault, an
        Export-Clixml file or an environment variable.
        A summary is returned and written to <outputPath>\Batch\batch-<time>.json; use -FailOnError so that a scheduled
        task fails (non-zero exit code) when a target failed.
    .PARAMETER ConfigPath
        JSON configuration (see Examples\batch-config.sample.json and the README).
    .PARAMETER Target
        Names of the targets to run (default: all enabled targets).
    .PARAMETER OutputPath
        Overrides outputPath of the configuration.
    .PARAMETER ValidateOnly
        Reads the configuration and resolves all secrets, but contacts no domain and sends nothing.
    .PARAMETER FailOnError
        Throw at the end if a target failed, a failOnFinding code matched or a notification could not be sent.
    .PARAMETER Quiet
        Suppress the console output; the summary objects are still returned.
    .EXAMPLE
        Invoke-GPODocumentationBatch -ConfigPath D:\GPODoc\batch.json -FailOnError
    .EXAMPLE
        Invoke-GPODocumentationBatch -ConfigPath D:\GPODoc\batch.json -ValidateOnly
    .OUTPUTS
        System.Management.Automation.PSCustomObject, one per target
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [ValidateScript({ if (Test-Path -LiteralPath $_ -PathType Leaf) { $true } else { throw "The config file '$_' does not exist." } })]
        [string]$ConfigPath,

        [string[]]$Target,

        [ValidateScript({ Assert-FolderPath $_ })]
        [string]$OutputPath,

        [switch]$ValidateOnly,
        [switch]$FailOnError,
        [switch]$Quiet
    )

    $ConfigPath = $PSCmdlet.GetUnresolvedProviderPathFromPSPath($ConfigPath)
    if ($OutputPath) { $OutputPath = $PSCmdlet.GetUnresolvedProviderPathFromPSPath($OutputPath) }
    $config = Read-GPOBatchConfig -Path $ConfigPath -OutputPath $OutputPath
    $outputRoot = $PSCmdlet.GetUnresolvedProviderPathFromPSPath($config.OutputPath)

    $selected = @($config.Targets)
    if ($Target) {
        $unknown = @($Target | Where-Object { $_ -and ($selected.Name -notcontains $_) })
        if ($unknown.Count -gt 0) { throw "Unknown target(s): $($unknown -join ', '). Configured: $($selected.Name -join ', ')." }
        $selected = @($selected | Where-Object { $Target -contains $_.Name })
    } else {
        $selected = @($selected | Where-Object { $_.Enabled })
    }
    if ($selected.Count -eq 0) { throw 'No target selected (all targets are disabled).' }
    $version = [string]$ExecutionContext.SessionState.Module.Version
    $say = { param($status, $message, $detail = '') if (-not $Quiet) { Write-ConsoleStatus -Status $status -Message $message -Detail $detail } }

    if (-not $Quiet) {
        Write-ConsoleBox -Title ('GPODocumentation {0} - batch, {1} target(s)' -f $version, $selected.Count) -Line @(
            "Config: $ConfigPath", "Output: $outputRoot", $(if ($ValidateOnly) { 'Mode: validate only (no domain is contacted, nothing is sent)' } else { 'Run as: {0}\{1} on {2}' -f $env:USERDOMAIN, $env:USERNAME, $env:COMPUTERNAME }))
    }

    if ($ValidateOnly) {
        foreach ($item in $selected) {
            $problem = $null
            try {
                if ($item.Credential) { $null = Resolve-GPOBatchReference -Reference $item.Credential -As Credential }
                if ($item.Notification) { $null = Resolve-GPOBatchNotification -Notification $item.Notification }
            } catch {
                $problem = $_.Exception.Message
            }
            & $say $(if ($problem) { 'FAIL' } else { 'OK' }) ('{0}: {1}' -f $item.Name, $(if ($problem) { $problem } else { 'configuration and secrets are valid' }))
            [pscustomobject]@{ Name = $item.Name; Domain = $item.Domain; Status = $(if ($problem) { 'Invalid' } else { 'Valid' }); Error = $problem }
        }
        return
    }

    $results = [System.Collections.Generic.List[object]]::new()
    $index = 0
    foreach ($item in $selected) {
        $index++
        $clock = [System.Diagnostics.Stopwatch]::StartNew()
        $label = if ($item.Domain) { $item.Domain } else { $item.Name }
        $outcome = [ordered]@{
            Name = $item.Name; Domain = $item.Domain; Status = 'Succeeded'; GpoCount = 0; ChangeCount = 0; FindingCount = 0
            DurationSeconds = 0; RunPath = $null; Error = $null; NotificationSent = $null; NotificationReason = $null; BenchmarkPath = $null
        }
        $result = $null
        try {
            $call = @{ OutputPath = $outputRoot; CustomerName = $item.CustomerName; Quiet = $true }
            if ($item.Domain) { $call.Domain = $item.Domain }
            if ($item.Server) { $call.Server = $item.Server }
            if ($item.Credential) { $call.Credential = Resolve-GPOBatchReference -Reference $item.Credential -As Credential }
            foreach ($key in $item.Parameters.Keys) { $call[$key] = $item.Parameters[$key] }
            $result = @(New-GPODocumentation @call) | Where-Object { $_.PSObject.Properties['RunPath'] } | Select-Object -Last 1
            if (-not $result) { throw 'New-GPODocumentation returned no result.' }
            $outcome.Domain = $result.Domain
            $outcome.GpoCount = $result.GpoCount
            $outcome.ChangeCount = @($result.Changes | Where-Object { $_.Type -ne 'Initial' }).Count
            $outcome.FindingCount = $result.FindingCount
            $outcome.RunPath = $result.RunPath
            if ($result.PSObject.Properties['BenchmarkPath']) { $outcome.BenchmarkPath = $result.BenchmarkPath }
            $matching = @(@($result.Findings) | Where-Object { $_.Code -in $item.FailOnFinding })
            if ($matching.Count -gt 0) {
                $outcome.Status = 'FindingsExceeded'
                $outcome.Error = 'failOnFinding matched: ' + (($matching | Group-Object Code | ForEach-Object { '{0} x {1}' -f $_.Count, $_.Name }) -join ', ')
            }
        } catch {
            $outcome.Status = 'Failed'
            $outcome.Error = $_.Exception.Message
        }

        if ($item.Notification) {
            $notificationState = Join-Path (Join-Path (Join-Path $outputRoot 'Batch') 'State') ($item.Name -replace '[^A-Za-z0-9._-]', '_')
            try {
                $send = Resolve-GPOBatchNotification -Notification $item.Notification
                $send.StatePath = $notificationState
                $notify = $result
                $failureNotice = $outcome.Status -eq 'Failed'
                if ($failureNotice) {
                    $onFailure = -not ($item.Notification.Contains('onFailure') -and -not $item.Notification['onFailure'])
                    $notify = if ($onFailure) {
                        [pscustomobject]@{
                            Domain = $label; Forest = ''; DomainController = ''; RunPath = Join-Path $outputRoot ('Batch\{0}' -f $item.Name); IndexPath = ''
                            GpoCount = 0; FindingCount = 1; DurationSeconds = 0; Changes = @()
                            Findings = @([pscustomobject]@{ GpoName = '(batch)'; Code = 'DocumentationFailed'; Finding = $outcome.Error; GpoId = $label })
                        }
                    } else { $null }
                    $send.CriticalFinding = @(if ($send.ContainsKey('CriticalFinding')) { $send.CriticalFinding } else { $script:CriticalFindingCode }) + 'DocumentationFailed'
                }
                if ($notify) {
                    $sent = $notify | Send-GPODocumentationNotification @send -ErrorAction SilentlyContinue -ErrorVariable sendError
                    $outcome.NotificationSent = [bool]$sent.Sent
                    $outcome.NotificationReason = $sent.Reason
                }
            } catch {
                $outcome.NotificationSent = $false
                $outcome.NotificationReason = "failed: $($_.Exception.Message)"
            }
        }
        $outcome.DurationSeconds = [math]::Round($clock.Elapsed.TotalSeconds, 1)
        $entry = [pscustomobject]$outcome
        $results.Add($entry)

        $seconds = [string]::Format([cultureinfo]::InvariantCulture, '{0:0.0}', $entry.DurationSeconds)
        switch ($entry.Status) {
            'Succeeded' {
                & $say 'OK' ('[{0}/{1}] {2} ({3}): {4} GPOs, {5} change(s), {6} finding(s) [{7} s]' -f $index, $selected.Count, $item.Name, $entry.Domain, $entry.GpoCount, $entry.ChangeCount, $entry.FindingCount, $seconds)
            }
            'FindingsExceeded' {
                & $say 'WARN' ('[{0}/{1}] {2} ({3}): {4} GPOs, {5} change(s), {6} finding(s) [{7} s]' -f $index, $selected.Count, $item.Name, $entry.Domain, $entry.GpoCount, $entry.ChangeCount, $entry.FindingCount, $seconds) $entry.Error
            }
            default {
                & $say 'FAIL' ('[{0}/{1}] {2}: failed [{3} s]' -f $index, $selected.Count, $item.Name, $seconds) $entry.Error
            }
        }
        if ($entry.NotificationReason -and $entry.NotificationSent -eq $false) { & $say 'WARN' ('{0}: notification not sent - {1}' -f $item.Name, $entry.NotificationReason) }
    }

    $summaryFolder = Join-Path $outputRoot 'Batch'
    $null = New-Item -ItemType Directory -Path $summaryFolder -Force
    $summaryFile = Join-Path $summaryFolder ('batch-{0}.json' -f (Get-Date -Format 'yyyyMMdd-HHmmss'))
    Write-Utf8File -Path $summaryFile -Content ([ordered]@{
            Tool = 'GPODocumentation'; Version = $version; Generated = (Get-Date).ToString('o'); Host = $env:COMPUTERNAME
            Config = $ConfigPath; Targets = @($results)
        } | ConvertTo-Json -Depth 5)

    $failed = @($results | Where-Object { $_.Status -ne 'Succeeded' -or $_.NotificationSent -eq $false })
    if (-not $Quiet) {
        $rows = [System.Collections.Generic.List[object]]::new()
        $colors = [System.Collections.Generic.List[string]]::new()
        foreach ($entry in $results) {
            $rows.Add(@($entry.Name, $entry.Status, $entry.GpoCount, $entry.ChangeCount, $entry.FindingCount,
                    $(if ($null -eq $entry.NotificationSent) { '-' } elseif ($entry.NotificationSent) { 'sent' } else { 'FAILED' }), $entry.DurationSeconds))
            $colors.Add($(if ($entry.Status -eq 'Failed') { 'Red' } elseif ($entry.Status -eq 'FindingsExceeded' -or $entry.NotificationSent -eq $false) { 'Yellow' } else { 'Gray' }))
        }
        Write-ConsoleSection -Title 'Summary'
        Write-ConsoleTable -Column 'Target', 'Status', 'GPOs', 'Changes', 'Findings', 'Notification', 'Seconds' -Row $rows -RowColor $colors
        Write-ConsoleLine ''
        Write-ConsoleLine ('  Summary file: {0}' -f $summaryFile) 'Cyan'
        Write-ConsoleLine ''
    }
    $results.ToArray()
    if ($FailOnError -and $failed.Count -gt 0) {
        throw ('Batch finished, but {0} of {1} target(s) have a problem: {2}. See {3}' -f $failed.Count, $results.Count, (($failed | ForEach-Object { '{0} ({1})' -f $_.Name, $(if ($_.Status -ne 'Succeeded') { $_.Status } else { 'notification' }) }) -join ', '), $summaryFile)
    }
}

#endregion

#region Orchestration

function Get-EmptyGPO {
    <#
    .SYNOPSIS
        Finds GPOs that contain no configured settings, optionally only those that are linked.
    .DESCRIPTION
        A GPO counts as empty when neither the computer nor the user configuration contains a configured
        setting. Linked empty GPOs have no effect, but still slow down policy processing and clutter the
        link order, so they are candidates for clean-up. A GPO whose report cannot be read is returned with
        IsEmpty = $null and ReadError set, it is never reported as empty or as fine.
        Links on the domain, OUs and sites are considered. GPOs whose sections are merely DISABLED but
        still hold settings are not empty (see the AllSettingsDisabled finding of New-GPODocumentation).
        A GPO whose report shows no setting but that has client-side extensions of a third party (for example
        Citrix) is skipped: its content cannot be read from the report, so it is not reported as empty.
    .PARAMETER LinkedOnly
        Return only GPOs with at least one enabled link.
    .PARAMETER Domain
        DNS name of the domain. Default: the domain of the local computer.
    .PARAMETER Server
        Domain controller to use. Default: located automatically.
    .PARAMETER Credential
        Account for the target domain (UPN or DOMAIN\user), e.g. from an admin forest.
    .EXAMPLE
        Get-EmptyGPO -LinkedOnly | Format-Table GpoName, LinkedTo
    .EXAMPLE
        Get-EmptyGPO -Domain customer.local -Credential (Get-Credential) | Export-Csv EmptyGpos.csv -NoTypeInformation
    .OUTPUTS
        System.Management.Automation.PSCustomObject
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [switch]$LinkedOnly,

        [ValidateScript({ Assert-DnsHostName $_ 'domain name' })]
        [string]$Domain,

        [ValidateScript({ Assert-DnsHostName $_ 'server name' })]
        [string]$Server,

        [pscredential]$Credential
    )

    Assert-ValidCredential -Credential $Credential
    Import-GPORequiredModule -Name 'GroupPolicy', 'ActiveDirectory'
    $target = Resolve-GPOTarget -Domain $Domain -Server $Server -Credential $Credential
    Write-Verbose "Target domain $($target.Domain) via $($target.Server)"
    $parameters = @{ Domain = $target.Domain; Server = $target.Server; Credential = $Credential; LinkedOnly = $LinkedOnly }
    Invoke-AsCredential -Credential $Credential -ArgumentList (, $parameters) -ScriptBlock {
        param($p)
        Invoke-EmptyGPOCore @p
    }
}

function Invoke-EmptyGPOCore {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$Domain,
        [Parameter(Mandatory)][string]$Server,
        [pscredential]$Credential,
        [switch]$LinkedOnly
    )

    $common = @{ Domain = $Domain; Server = $Server }
    $adCredential = @{}
    if ($Credential) { $adCredential.Credential = $Credential }

    $inventory = @(Get-GPOInventory @common)
    $nameById = @{}
    foreach ($gpo in $inventory) { $nameById[$gpo.Id] = $gpo.DisplayName }
    $containers = @(Get-GPOContainerInventory @common @adCredential)
    try {
        $containers += @(Get-GPOSiteContainerInventory -GpoNameById $nameById @common @adCredential)
    } catch {
        Write-Warning "Site links could not be read, GPOs linked only to a site may be reported as unlinked: $($_.Exception.Message)"
    }

    $linksById = @{}
    foreach ($row in (ConvertTo-GPOLinkRow -Container $containers)) {
        if (-not $linksById.ContainsKey($row.GpoId)) { $linksById[$row.GpoId] = [System.Collections.Generic.List[object]]::new() }
        $linksById[$row.GpoId].Add($row)
    }

    $index = 0
    foreach ($gpo in ($inventory | Sort-Object DisplayName)) {
        $index++
        Write-Progress -Activity 'Checking GPO content' -Status $gpo.DisplayName `
            -PercentComplete (100 * $index / $inventory.Count)
        $links = @(if ($linksById.ContainsKey($gpo.Id)) { $linksById[$gpo.Id] })
        $active = @($links | Where-Object { $_.Enabled })
        if ($LinkedOnly -and $active.Count -eq 0) { continue }

        $isEmpty = $null
        $readError = $null
        $parsed = $null
        try {
            $xml = Get-GPOReport -Guid $gpo.Id -ReportType Xml @common -ErrorAction Stop
            $parsed = ConvertFrom-GPOReportXml -XmlText $xml
            $isEmpty = $parsed.IsEmpty -or (@(Get-GPOSettingRow -XmlText $xml).Count -eq 0)
        } catch {
            $readError = $_.Exception.Message
            Write-Warning "Report of '$($gpo.DisplayName)' could not be read: $readError"
        }
        # Content of a third-party extension (for example Citrix) is not shown by the report: not empty, not reported.
        if ($isEmpty -and $gpo.PSObject.Properties['ExtensionGuid'] -and @($gpo.ExtensionGuid).Count -gt 0) { continue }
        if ($isEmpty -eq $false) { continue }

        [pscustomobject]@{
            GpoName         = $gpo.DisplayName
            GpoId           = $gpo.Id
            Status          = $gpo.Status
            IsEmpty         = $isEmpty
            ActivelyLinked  = $active.Count -gt 0
            LinkCount       = $links.Count
            LinkedTo        = (@($links | ForEach-Object { if ($_.Enabled) { $_.Target } else { '{0} (disabled)' -f $_.Target } }) -join '; ')
            ComputerEnabled = if ($parsed) { $parsed.ComputerEnabled } else { $null }
            UserEnabled     = if ($parsed) { $parsed.UserEnabled } else { $null }
            Modified        = $gpo.ModificationTime
            ReadError       = $readError
        }
    }
    Write-Progress -Activity 'Checking GPO content' -Completed
}

function Get-GPOEffectivePolicy {
    <#
    .SYNOPSIS
        Shows which GPOs really apply to computers or users, with security filtering and WMI filters taken into account.
    .DESCRIPTION
        Answers "which GPOs apply to this computer or user, in which order, and why does a linked GPO not apply?" from
        Active Directory alone (no access to the client needed):
        - links on the domain and OUs, Enforced, Block Inheritance and Link Order (like the effective policy of an OU),
        - security filtering: the computer or user (with nested groups, Everyone and Authenticated Users) needs
          "Apply group policy" on the GPO and must not be denied apply or read; GPOs filtered to AD groups therefore apply
          only to members of these groups,
        - a disabled computer or user configuration,
        - WMI filters: the WQL rules are read from AD; they are evaluated on the computer with -EvaluateWmiFilter,
          otherwise the GPO is reported as Conditional (it may apply, depending on the filter).
        Each row has State Applied, Conditional or NotApplied and a Reason. Precedence 1 wins; GPOs that do not apply have
        precedence 0. Site links are not part of the model. A real Resultant Set of Policy of the client stays the
        reference for what was really processed (see Compare-GroupPolicySettings).
    .PARAMETER Computer
        Computer names or DNS host names. The computer configuration of the GPOs is evaluated.
    .PARAMETER User
        sAMAccountNames or user principal names. The user configuration of the GPOs is evaluated.
    .PARAMETER EvaluateWmiFilter
        Run the WQL rules of the WMI filters on each computer (CIM, needs local administrator rights on the computer).
        Users are never evaluated this way; a WMI filter on a GPO for a user is reported as Conditional.
    .PARAMETER OnlyApplied
        Return only GPOs that apply or may apply (State Applied or Conditional).
    .PARAMETER Domain
        DNS name of the domain. Default: the domain of the local computer.
    .PARAMETER Server
        Domain controller to use. Default: located automatically.
    .PARAMETER Credential
        Account for the target domain (UPN or DOMAIN\user), e.g. from an admin forest.
    .EXAMPLE
        Get-GPOEffectivePolicy -Computer SRV01 | Format-Table Precedence, GpoName, State, Reason
    .EXAMPLE
        Get-GPOEffectivePolicy -Computer SRV01 -EvaluateWmiFilter -OnlyApplied
    .EXAMPLE
        Get-GPOEffectivePolicy -User jdoe -Domain customer.local -Credential (Get-Credential)
    .OUTPUTS
        System.Management.Automation.PSCustomObject
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [ValidateNotNullOrEmpty()]
        [string[]]$Computer,

        [ValidateNotNullOrEmpty()]
        [string[]]$User,

        [switch]$EvaluateWmiFilter,
        [switch]$OnlyApplied,

        [ValidateScript({ Assert-DnsHostName $_ 'domain name' })]
        [string]$Domain,

        [ValidateScript({ Assert-DnsHostName $_ 'server name' })]
        [string]$Server,

        [pscredential]$Credential
    )

    if (-not $Computer -and -not $User) { throw 'Specify at least one -Computer or -User.' }
    Assert-ValidCredential -Credential $Credential
    Import-GPORequiredModule -Name 'GroupPolicy', 'ActiveDirectory'
    $target = Resolve-GPOTarget -Domain $Domain -Server $Server -Credential $Credential
    Write-Verbose "Target domain $($target.Domain) via $($target.Server)"
    $parameters = @{
        Domain = $target.Domain; Server = $target.Server; Credential = $Credential; Computer = $Computer; User = $User
        EvaluateWmiFilter = $EvaluateWmiFilter; OnlyApplied = $OnlyApplied
    }
    Invoke-AsCredential -Credential $Credential -ArgumentList (, $parameters) -ScriptBlock {
        param($p)
        Invoke-GPOEffectivePolicyCore @p
    }
}

function Invoke-GPOEffectivePolicyCore {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$Domain,
        [Parameter(Mandatory)][string]$Server,
        [pscredential]$Credential,
        [string[]]$Computer,
        [string[]]$User,
        [switch]$EvaluateWmiFilter,
        [switch]$OnlyApplied
    )

    $common = @{ Domain = $Domain; Server = $Server }
    $adCredential = @{}
    if ($Credential) { $adCredential.Credential = $Credential }

    $inventory = @(Get-GPOInventory @common)
    $containers = @(Get-GPOContainerInventory @common @adCredential)
    $effective = @(Get-GPOEffectiveOrder -Container $containers)
    $containerDn = @($containers | Where-Object { $_.Scope -ne 'Site' } | ForEach-Object { $_.DistinguishedName })
    $wmiFilter = @()
    if (@($inventory | Where-Object { $_.WmiFilterName }).Count -gt 0) {
        try {
            $wmiFilter = @(Get-GPOWmiFilterInventory @common)
        } catch {
            Write-Warning "The WMI filters could not be read, GPOs with a WMI filter are reported as Conditional: $($_.Exception.Message)"
        }
    }

    $principals = @(
        foreach ($name in @($Computer | Where-Object { $_ })) { [pscustomobject]@{ Scope = 'Computer'; Context = (Get-GPOComputerContext -ComputerName $name @common) } }
        foreach ($name in @($User | Where-Object { $_ })) { [pscustomobject]@{ Scope = 'User'; Context = (Get-GPOUserContext -UserName $name @common) } }
    )
    foreach ($entry in $principals) {
        $rows = @(Get-GPOAppliedPolicy -Principal $entry.Context -Scope $entry.Scope -EffectiveOrder $effective -ContainerDn $containerDn `
                -Inventory $inventory -WmiFilter $wmiFilter -EvaluateWmi:($EvaluateWmiFilter -and $entry.Scope -eq 'Computer'))
        if ($OnlyApplied) { $rows = @($rows | Where-Object { $_.State -ne 'NotApplied' }) }
        $rows
    }
}

function New-GPODocumentation {
    <#
    .SYNOPSIS
        Creates the complete GPO documentation of a domain.
    .DESCRIPTION
        Produces in <OutputPath>\<domain>\<timestamp>:
        index.html (inventory, links and precedence per OU, change log), GPOs\<name>.html (one page per GPO
        following the documentation template), Reports\ (native HTML/XML report per GPO), AllGPOs.html,
        Backup\ (Backup-GPO -All), Inventory.csv, Links.csv, EffectivePolicy.csv and Settings.csv.
        Persistent next to the run folders: GPOMetadata.csv (manually maintained purpose, impact, test and
        approval), ChangeLog.csv (changes detected between runs) and State\ (snapshots).
    .PARAMETER OutputPath
        Root folder of the documentation. Defaults to .\GPODocumentation. A sub folder per target domain is
        created below it, so change log, metadata and snapshots of different customers never mix.
    .PARAMETER Domain
        DNS name of the domain to document. Default: the domain of the COMPUTER the tool runs on (the
        member server), not the domain of the logged-on account. That makes it safe to run from a customer
        member server while logged on with an admin forest account.
    .PARAMETER Server
        Domain controller to query. Default: one is located for the target domain and used for all calls.
    .PARAMETER Credential
        Account for the target domain (UPN admin@adminforest.local or DOMAIN\user), e.g. a privileged account
        from a separate admin forest. Without it the current account is used. The credential is applied
        like "runas /netonly": local file access stays with the current user, all network access to
        the target domain uses the given account.
    .PARAMETER SkipBackup
        Do not run Backup-GPO.
    .PARAMETER SkipSites
        Do not document GPO links on AD sites.
    .PARAMETER Quiet
        Suppress the console output (banner, progress steps and summary). The result object is still returned.
        Without it a plain ASCII, colored summary is printed (NO_COLOR disables the colors).
    .PARAMETER CustomerName
        Customer or project name shown in the reports and stored in Summary.json.
    .PARAMETER StaleAfterDays
        Report GPOs that were not modified for this many days (finding Stale). 0 = off (default).
    .PARAMETER RequireComment
        Report GPOs without a comment (GPMC tab "Comment", finding NoComment).
    .PARAMETER SkipSysvolScan
        Do not scan SYSVOL for GPP cpassword (MS14-025).
    .PARAMETER SkipRegistryPol
        Do not read the registry values (registry.pol in SYSVOL: key, value name, type, data) of the GPOs. Without
        this switch they are documented in the category "Registry-Werte" and in RegistryValues.csv, so a setting
        can be looked up (for example at https://gpsearch.azurewebsites.net/).
    .PARAMETER SkipChangeOrigin
        Do not read time and originating domain controller of changed GPOs and links from the replication metadata.
        Without this switch every change in the change log gets the column "Geaendert (laut AD)": time and DC of the last change.
        The cost is one metadata query per changed object against the DC in use, never a query of all DCs.
    .PARAMETER ResolveChangedBy
        Also find the ACCOUNT that made each change: the Security log of the originating DC is searched for event 5136
        in a short time window around the change. Needs "Audit Directory Service Changes" on the DCs (with an audit entry
        on the GPO objects) and read access to the Security log; otherwise the change log says "nicht ermittelbar" ("not determinable" in English).
        Costs one event log query per changed object on ONE DC (the originating one).
    .PARAMETER SkipHtmlReports
        Do not write the native HTML reports (AllGPOs.html and Reports\*.html). The XML report per GPO is still
        exported because all settings are read from it. This saves the most expensive part of the run in large
        forests; the GPO pages then have no link to the native report.
    .PARAMETER ThrottleLimit
        Maximum number of parallel workers for reading the registry values (1-64, default 8). Parallel processing
        is only used on PowerShell 7+ and with at least 20 GPOs; Windows PowerShell 5.1 reads sequentially.
    .PARAMETER KeepRuns
        Keep only the newest n run folders of the domain after the run (minimum 2, 0 = keep all). ChangeLog.csv,
        GPOMetadata.csv and State are never deleted.
    .PARAMETER FailOnFinding
        Finding codes that make the command fail AFTER the documentation was written (terminating error, so
        "pwsh -File" returns a non-zero exit code). The result object is still emitted before the error.
    .PARAMETER Forest
        Document EVERY domain of the forest of the target domain (root domain and all child and tree domains), one after the other,
        with the same parameters. Each domain gets its own folder <OutputPath>\<domain>\<timestamp>. Without -Forest only the one
        domain is documented (the domain of the local computer or -Domain). The account (-Credential or the current account) must be
        allowed to read the GPOs of every domain; -Server only applies to the start domain, a domain controller is located for each other
        domain. A domain that fails (unreachable, no permission) does not stop the others; after all domains the command throws
        and lists the failed ones.
    .PARAMETER ExcludeDomain
        With -Forest: DNS names of domains to skip, for example a domain that is known to be unreachable.
    .PARAMETER Benchmark
        Also rate the hardening of the GPOs against security benchmarks: writes SecurityBenchmark.html (own layout with scores and grades)
        and the CSV files BenchmarkResults.csv, BenchmarkScores.csv and BenchmarkRules.csv (for Excel and pivot tables) into the run folder
        and links the report in index.html. Without -BenchmarkComputer and -BenchmarkTargetOu the Domain Controllers OU is evaluated.
        A failing benchmark never stops the documentation. Details: Invoke-GPOSecurityBenchmark.
    .PARAMETER BenchmarkProfile
        Profiles to evaluate: MS-Baseline (default), CIS-L1, CIS-L2, STIG or the name of the imported baseline (-BaselinePath) or of your own catalog (-CatalogPath).
    .PARAMETER BenchmarkComputer
        Computers to evaluate one by one (security filtering of each computer is taken into account).
    .PARAMETER BenchmarkTargetOu
        Distinguished names of OUs (or the domain) to evaluate as a whole, for example the OU of the member servers.
    .PARAMETER BenchmarkRecurse
        With -BenchmarkTargetOu: rate the Windows Server computers of the OUs and of all OUs below them one by one instead of the OU as a whole.
    .PARAMETER BaselinePath
        Folder with the GPO backups of a security baseline (for example from the Microsoft Security Compliance Toolkit) to test against.
    .PARAMETER BaselineName
        Profile name of the imported baseline (default: name of the folder).
    .PARAMETER CatalogPath
        Own catalog files or folders with *.json files (for example created with New-GPOBenchmarkCatalog) instead of the built-in catalog. Name the profile of the catalog with -BenchmarkProfile.
    .PARAMETER DeviationFile
        CSV with documented, justified deviations (RuleId, Reason, optional Target, Profile, ApprovedBy, ExpiresOn).
    .PARAMETER EvaluateWmiFilter
        Evaluate the WMI filters on the computers of -BenchmarkComputer (needs administrator rights on them).
    .PARAMETER Language
        Language of everything that is generated: the HTML pages (index, GPO pages, benchmark report) and the text of the findings: de (German, default) or en (English).
        The names of the CSV columns and the codes stay the same. Keep the language the same between runs that you compare, because the texts of the findings and some
        setting values are stored in the language of the run.
    .EXAMPLE
        New-GPODocumentation -OutputPath D:\GPO-Dokumentation -Verbose
    .EXAMPLE
        # Documentation plus security benchmark of the domain controllers and the server OU against the Microsoft baseline and CIS Level 1:
        New-GPODocumentation -OutputPath D:\GPO-Dokumentation -Benchmark -BenchmarkProfile MS-Baseline, CIS-L1 -BenchmarkTargetOu 'OU=Domain Controllers,DC=corp,DC=local', 'OU=Server,DC=corp,DC=local'
    .EXAMPLE
        # Document the whole forest (root domain and all child domains), one folder per domain:
        New-GPODocumentation -Forest -OutputPath D:\GPO-Dokumentation -Credential (Get-Credential 'adm-jt@corp.local')
    .EXAMPLE
        # On a member server of customer.local, logged on as admin from the admin forest:
        New-GPODocumentation -OutputPath D:\Docs -Credential (Get-Credential 'adm-jt@adminforest.local')
    .EXAMPLE
        # Document a different domain/forest than the one of the local computer:
        New-GPODocumentation -Domain other.customer.com -Credential (Get-Credential) -OutputPath D:\Docs
    .OUTPUTS
        System.Management.Automation.PSCustomObject
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [ValidateScript({ Assert-FolderPath $_ })]
        [string]$OutputPath = (Join-Path (Get-Location).Path 'GPODocumentation'),

        [ValidateScript({ Assert-DnsHostName $_ 'domain name' })]
        [string]$Domain,

        [ValidateScript({ Assert-DnsHostName $_ 'server name' })]
        [string]$Server,

        [pscredential]$Credential,

        [switch]$SkipBackup,
        [switch]$SkipSites,
        [switch]$Quiet,

        [ValidateLength(0, 100)]
        [string]$CustomerName,

        [ValidateRange(0, 36500)]
        [int]$StaleAfterDays = 0,

        [switch]$RequireComment,
        [switch]$SkipSysvolScan,
        [switch]$SkipRegistryPol,
        [switch]$SkipHtmlReports,
        [switch]$SkipChangeOrigin,
        [switch]$ResolveChangedBy,

        [switch]$Forest,

        [ValidateScript({ Assert-DnsHostName $_ 'domain name' })]
        [string[]]$ExcludeDomain,

        [switch]$Benchmark,

        [ValidateNotNullOrEmpty()]
        [string[]]$BenchmarkProfile,

        [ValidateNotNullOrEmpty()]
        [string[]]$BenchmarkComputer,

        [ValidateNotNullOrEmpty()]
        [string[]]$BenchmarkTargetOu,

        [switch]$BenchmarkRecurse,

        [ValidateScript({ if (Test-Path -LiteralPath $_ -PathType Container) { $true } else { throw "The baseline folder '$_' does not exist." } })]
        [string]$BaselinePath,

        [ValidateNotNullOrEmpty()]
        [string]$BaselineName,

        [ValidateScript({ if (Test-Path -LiteralPath $_) { $true } else { throw "The catalog path '$_' does not exist." } })]
        [string[]]$CatalogPath,

        [ValidateScript({ if (Test-Path -LiteralPath $_ -PathType Leaf) { $true } else { throw "The deviation file '$_' does not exist." } })]
        [string]$DeviationFile,

        [switch]$EvaluateWmiFilter,

        [ValidateSet('de', 'en')]
        [string]$Language = 'de',

        [ValidateRange(1, 64)]
        [int]$ThrottleLimit = 8,

        [ValidateScript({ if ($_ -eq 0 -or ($_ -ge 2 -and $_ -le 1000)) { $true } else { throw 'KeepRuns must be 0 (keep all) or between 2 and 1000.' } })]
        [int]$KeepRuns = 0,

        [ValidateSet('CpasswordFound', 'NoAuthenticatedUsersRead', 'EmptyLinked', 'ReportFailed', 'NonAdminEdit', 'AllSettingsDisabled',
            'UnknownTrustee', 'ForeignDomainEdit', 'SettingsNotShown', 'NoApplyPermission', 'VersionMismatch', 'DanglingLink', 'Unlinked', 'AllLinksDisabled', 'Empty', 'Stale', 'NoComment')]
        [string[]]$FailOnFinding = @()
    )

    Assert-ValidCredential -Credential $Credential
    if (-not $Benchmark -and ($BenchmarkProfile -or $BenchmarkComputer -or $BenchmarkTargetOu -or $BenchmarkRecurse -or $BaselinePath -or $BaselineName -or $CatalogPath -or $DeviationFile -or $EvaluateWmiFilter)) {
        throw 'The benchmark parameters (-BenchmarkProfile, -BenchmarkComputer, -BenchmarkTargetOu, -BenchmarkRecurse, -BaselinePath, -BaselineName, -CatalogPath, -DeviationFile, -EvaluateWmiFilter) need -Benchmark.'
    }
    if ($BenchmarkRecurse -and -not $BenchmarkTargetOu) { throw '-BenchmarkRecurse needs -BenchmarkTargetOu.' }
    if ($Benchmark -and $SkipRegistryPol) {
        Write-Warning 'With -SkipRegistryPol the registry based benchmark checks cannot be evaluated and are reported as not configured.'
    }
    if ($ExcludeDomain -and -not $Forest) { throw '-ExcludeDomain needs -Forest.' }
    if ($Forest) {
        $forestParameter = @{}
        foreach ($key in $PSBoundParameters.Keys) { if ($key -notin 'Forest', 'Domain', 'Server', 'ExcludeDomain') { $forestParameter[$key] = $PSBoundParameters[$key] } }
        $forestParameter.Quiet = [bool]$Quiet
        Import-GPORequiredModule -Name 'GroupPolicy', 'ActiveDirectory'
        $start = Resolve-GPOTarget -Domain $Domain -Server $Server -Credential $Credential
        $forestDomain = @(Invoke-AsCredential -Credential $Credential -ArgumentList (, @{ Server = $start.Server }) -ScriptBlock {
                param($p)
                (Get-ADForest -Server $p.Server -ErrorAction Stop).Domains
            } | ForEach-Object { [string]$_ } | Where-Object { $_ })
        if ($forestDomain.Count -eq 0) { throw "The forest of '$($start.Domain)' reports no domains." }
        if ($forestDomain -notcontains $start.Domain) { $forestDomain = @($start.Domain) + $forestDomain }
        if ($ExcludeDomain) {
            $skipped = @($forestDomain | Where-Object { $_ -in $ExcludeDomain })
            $forestDomain = @($forestDomain | Where-Object { $_ -notin $ExcludeDomain })
            foreach ($name in $skipped) { Write-Warning "Domain $name is skipped (-ExcludeDomain)." }
            if ($forestDomain.Count -eq 0) { throw 'All domains of the forest are excluded.' }
        }
        if (-not $Quiet) {
            Write-ConsoleBox -Title ('GPODocumentation {0} - forest {1}, {2} domain(s)' -f $ExecutionContext.SessionState.Module.Version, $start.Forest, $forestDomain.Count) -Line @(
                ('Domains: {0}' -f ($forestDomain -join ', ')), ('Start domain: {0} via {1}' -f $start.Domain, $start.Server))
        }
        $failed = [System.Collections.Generic.List[string]]::new()
        $table = [System.Collections.Generic.List[object]]::new()
        foreach ($forestEntry in $forestDomain) {
            $call = @{} + $forestParameter
            $call.Domain = $forestEntry
            if ($Server -and $forestEntry -eq $start.Domain) { $call.Server = $Server }
            $lastResult = $null
            try {
                # Streamed, so the result of a domain is still emitted when -FailOnFinding throws after the documentation was written.
                New-GPODocumentation @call | ForEach-Object { if ($_.PSObject.Properties['RunPath']) { $lastResult = $_ }; $_ }
                $table.Add(@($forestEntry, $lastResult.GpoCount, $lastResult.FindingCount, 'OK'))
            } catch {
                $failed.Add(('{0}: {1}' -f $forestEntry, $_.Exception.Message))
                $table.Add(@($forestEntry, $(if ($lastResult) { $lastResult.GpoCount } else { '' }), $(if ($lastResult) { $lastResult.FindingCount } else { '' }), 'FAILED'))
                Write-Warning ('Domain {0} failed: {1}' -f $forestEntry, $_.Exception.Message)
            }
        }
        if (-not $Quiet) {
            Write-ConsoleSection -Title 'Forest summary'
            Write-ConsoleTable -Column 'Domain', 'GPOs', 'Findings', 'Status' -Row $table.ToArray() -RowColor @($table | ForEach-Object { if ($_[3] -eq 'OK') { 'Green' } else { 'Red' } })
        }
        if ($failed.Count -gt 0) {
            $failedName = @($table | Where-Object { $_[3] -ne 'OK' } | ForEach-Object { "'$($_[0])'" })
            throw "Forest documentation finished, but $($failed.Count) of $($forestDomain.Count) domain(s) failed: $($failed -join ' | ') All other domains were documented. To skip a domain that is known to be unreachable, add -ExcludeDomain $($failedName -join ', ')."
        }
        return
    }
    if ($ResolveChangedBy -and $SkipChangeOrigin) {
        throw '-ResolveChangedBy needs the change origin (time and domain controller); do not combine it with -SkipChangeOrigin.'
    }
    $OutputPath = $PSCmdlet.GetUnresolvedProviderPathFromPSPath($OutputPath)
    Import-GPORequiredModule -Name 'GroupPolicy', 'ActiveDirectory'

    $target = Resolve-GPOTarget -Domain $Domain -Server $Server -Credential $Credential
    $runAs = if ($Credential) { $Credential.UserName } else { '{0}\{1}' -f $env:USERDOMAIN, $env:USERNAME }
    Write-Verbose "Documenting $($target.Domain) (forest $($target.Forest)) via $($target.Server) as $runAs"
    $heading = @(
        ('Forest: {0}   Domain controller: {1}' -f $target.Forest, $target.Server)
        ('Run as: {0}   on: {1}' -f $runAs, $env:COMPUTERNAME)
    )
    if (-not $Quiet) {
        Write-ConsoleBox -Title ('GPODocumentation {0} - documenting {1} ({2})' -f
            $ExecutionContext.SessionState.Module.Version, $target.Domain, $target.NetBiosName) -Line (@(
                ('Domain determined from: {0}' -f $target.Source)) + $(if ($CustomerName) { ('Customer: {0}' -f $CustomerName) }) + $heading +
                ('Output: {0}' -f (Join-Path $OutputPath $target.Domain)))
    }

    $gt = $script:GpoText[$Language]
    $runInfo = [ordered]@{
        $gt.RunInfoDomain = ConvertTo-HtmlText ('{0} ({1})' -f $target.Domain, $target.NetBiosName)
        $gt.RunInfoForest = ConvertTo-HtmlText $target.Forest
        $gt.RunInfoDc     = ConvertTo-HtmlText $target.Server
        $gt.RunInfoSource = ConvertTo-HtmlText $target.Source
        $gt.RunInfoRunAs  = ConvertTo-HtmlText $runAs
        $gt.RunInfoRunOn  = ConvertTo-HtmlText $env:COMPUTERNAME
    }
    $parameters = @{
        DomainRoot = Join-Path $OutputPath $target.Domain
        Domain     = $target.Domain
        DomainSid  = $target.DomainSid
        Server     = $target.Server
        Credential = $Credential
        SkipBackup = $SkipBackup
        SkipSites  = $SkipSites
        RunInfo    = $runInfo
        Quiet      = $Quiet
        CustomerName   = $CustomerName
        StaleAfterDays = $StaleAfterDays
        RequireComment = $RequireComment
        SkipSysvolScan = $SkipSysvolScan
        SkipRegistryPol = $SkipRegistryPol
        ThrottleLimit   = $ThrottleLimit
        SkipHtmlReports = $SkipHtmlReports
        SkipChangeOrigin = $SkipChangeOrigin
        ResolveChangedBy = $ResolveChangedBy
        Benchmark = $Benchmark
        BenchmarkProfile = $BenchmarkProfile
        BenchmarkComputer = $BenchmarkComputer
        BenchmarkTargetOu = $BenchmarkTargetOu
        BenchmarkRecurse = $BenchmarkRecurse
        BaselinePath = $BaselinePath
        BaselineName = $BaselineName
        CatalogPath = $CatalogPath
        DeviationFile = $DeviationFile
        EvaluateWmiFilter = $EvaluateWmiFilter
        Language       = $Language
        KeepRuns       = $KeepRuns
        Forest         = $target.Forest
        NetBiosName    = $target.NetBiosName
    }

    $script:RecordedBy = $runAs
    $script:ReportLanguage = $Language
    $result = $null
    try {
        $result = @(Invoke-AsCredential -Credential $Credential -ArgumentList (, $parameters) -ScriptBlock {
                param($p)
                Invoke-GPODocumentationCore @p
            }) | Where-Object { $_.PSObject.Properties['RunPath'] } | Select-Object -Last 1
    } catch {
        # Without this a statement-terminating error would only skip the try statement and the lines below would add confusing follow-up errors.
        throw
    } finally {
        $script:RecordedBy = $null
        $script:ReportLanguage = 'de'
    }
    if (-not $Quiet -and $result) {
        Show-GPODocumentationSummary -RunPath $result.RunPath -Heading $heading
        if (@($result.Benchmark).Count -gt 0) {
            $overall = @($result.Benchmark | ForEach-Object { $_ | Select-Object -Property *, @{ Name = 'Category'; Expression = { '(All)' } } })
            Show-GPOBenchmarkSummary -Assessment ([pscustomobject]@{ Score = $overall }) -Path $result.BenchmarkPath
        } elseif ($Benchmark) {
            Write-ConsoleSection -Title 'Security benchmark'
            Write-ConsoleStatus -Status WARN -Message 'The benchmark was requested but not produced, only the documentation was written.' -Detail ([string]$result.BenchmarkError)
        }
    }
    $result
    if ($result -and $FailOnFinding.Count -gt 0) {
        $matching = @($result.Findings | Where-Object { $_.Code -in $FailOnFinding })
        if ($matching.Count -gt 0) {
            $codes = ($matching | Group-Object Code | ForEach-Object { '{0} x {1}' -f $_.Count, $_.Name }) -join ', '
            throw "Documentation finished, but $($matching.Count) finding(s) match -FailOnFinding: $codes. See $($result.RunPath)\Findings.csv"
        }
    }
}

function Invoke-GPODocumentationCore {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$DomainRoot,
        [Parameter(Mandatory)][string]$Domain,
        [string]$DomainSid,
        [Parameter(Mandatory)][string]$Server,
        [pscredential]$Credential,
        [switch]$SkipBackup,
        [switch]$SkipSites,
        [switch]$Quiet,
        [string]$CustomerName,
        [int]$StaleAfterDays = 0,
        [switch]$RequireComment,
        [switch]$SkipSysvolScan,
        [switch]$SkipRegistryPol,
        [int]$KeepRuns = 0,
        [string]$Forest,
        [string]$NetBiosName,
        [ValidateRange(1, 64)][int]$ThrottleLimit = 8,
        [switch]$SkipHtmlReports,
        [switch]$SkipChangeOrigin,
        [switch]$ResolveChangedBy,
        [switch]$Benchmark,
        [string[]]$BenchmarkProfile,
        [string[]]$BenchmarkComputer,
        [string[]]$BenchmarkTargetOu,
        [switch]$BenchmarkRecurse,
        [string]$BaselinePath,
        [string]$BaselineName,
        [string[]]$CatalogPath,
        [string]$DeviationFile,
        [switch]$EvaluateWmiFilter,
        [string]$Language = 'de',
        [System.Collections.Specialized.OrderedDictionary]$RunInfo
    )

    $common = @{ Domain = $Domain; Server = $Server }
    $adCredential = @{}
    if ($Credential) { $adCredential.Credential = $Credential }
    $domainName = $Domain
    $script:ReportLanguage = $Language

    $runPath = Join-Path $DomainRoot (Get-Date -Format 'yyyyMMdd-HHmmss')
    $pagePath = Join-Path $runPath 'GPOs'
    $reportPath = Join-Path $runPath 'Reports'
    $null = New-Item -ItemType Directory -Path $pagePath, $reportPath -Force
    $statePath = Join-Path $DomainRoot 'State'
    $metadataPath = Join-Path $DomainRoot 'GPOMetadata.csv'
    $changeLogPath = Join-Path $DomainRoot 'ChangeLog.csv'

    $clock = [System.Diagnostics.Stopwatch]::StartNew()
    $timings = [ordered]@{}
    $lastTick = @{ Seconds = 0.0 }
    $step = {
        param($index, $text, $detail)
        $now = $clock.Elapsed.TotalSeconds
        $timings[$text] = [math]::Round($now - $lastTick.Seconds, 1)
        $lastTick.Seconds = $now
        if (-not $Quiet) {
            $seconds = [string]::Format([cultureinfo]::InvariantCulture, '{0:0.0}', $timings[$text])
            Write-ConsoleStep -Index $index -Total 7 -Text $text -Result ('{0} ({1} s)' -f $detail, $seconds)
        }
    }
    Write-Verbose 'Reading GPO inventory'
    $inventory = @(Get-GPOInventory @common)
    if ($inventory.Count -eq 0) { throw "No GPOs found in '$domainName'." }
    $nameById = @{}
    foreach ($gpo in $inventory) { $nameById[$gpo.Id] = $gpo.DisplayName }
    & $step 1 'Reading GPO inventory' ('{0} GPOs' -f $inventory.Count)

    Write-Verbose 'Reading links of domain and OUs'
    $containers = @(Get-GPOContainerInventory @common @adCredential)
    if (-not $SkipSites) {
        try {
            $containers += @(Get-GPOSiteContainerInventory -GpoNameById $nameById @common @adCredential)
        } catch {
            Write-Warning "Site links could not be read: $($_.Exception.Message)"
        }
    }
    & $step 2 'Reading links of domain, OUs and sites' ('{0} link targets (domain, OUs, sites), {1} links' -f $containers.Count, @($containers | ForEach-Object { $_.Links }).Count)

    Write-Verbose 'Exporting native GPO reports'
    if (-not $SkipHtmlReports) { Get-GPOReport -All -ReportType Html -Path (Join-Path $runPath 'AllGPOs.html') @common }
    $reportInfoById = @{}
    foreach ($info in (Export-GPOReportSet -Inventory $inventory -ReportPath $reportPath -SkipHtml:$SkipHtmlReports @common)) {
        $reportInfoById[$info.GpoId] = $info
    }
    $reportFailures = @($reportInfoById.Values | Where-Object { $_.Error }).Count
    & $step 3 'Exporting native GPO reports' ('{0} {1}, {2} failed' -f $reportInfoById.Count, $(if ($SkipHtmlReports) { 'XML reports, HTML skipped' } else { 'reports' }), $reportFailures)

    $backupById = @{}
    if (-not $SkipBackup) {
        Write-Verbose 'Backing up GPOs'
        $backupParams = @{ Path = (Join-Path $runPath 'Backup'); Comment = "GPO documentation $domainName" }
        foreach ($backup in (Backup-GPOSet @backupParams @common)) { $backupById[$backup.GpoId] = $backup }
    }
    & $step 4 'Backing up GPOs' $(if ($SkipBackup) { 'skipped' } else { '{0} backups' -f $backupById.Count })

    Write-Verbose 'Detecting changes since the last run'
    $previous = Get-LatestGPOSnapshot -StatePath $statePath
    $current = New-GPOSnapshot -Inventory $inventory -Container $containers -ReportInfoById $reportInfoById -Domain $domainName
    $changes = @(Compare-GPOSnapshot -Previous $previous -Current $current)
    if ($previous -and $changes.Count -gt 0 -and -not $SkipChangeOrigin) {
        Write-Verbose 'Reading time and originating DC of the changes (replication metadata)'
        $changes = @(Add-GPOChangeOrigin -Change $changes -Domain $Domain -Server $Server -Credential $Credential -ResolveChangedBy:$ResolveChangedBy)
    }
    $changeLog = @(Add-GPOChangeLog -Path $changeLogPath -Change $changes)
    $snapshotFile = Save-GPOSnapshot -Snapshot $current -StatePath $statePath
    & $step 5 'Detecting changes since the last run' $(if ($previous) { '{0} change(s)' -f @($changes).Count } else { 'first run, baseline saved' })

    $null = Update-GPOMetadataFile -Path $metadataPath -Inventory $inventory
    $metadata = Import-GPOMetadata -Path $metadataPath

    $linkRows = @(ConvertTo-GPOLinkRow -Container $containers)
    $effective = @(Get-GPOEffectiveOrder -Container $containers)

    # Security checks (SYSVOL cpassword scan) and setting conflicts between effective GPOs.
    $cpasswordByGpo = @{}
    $sysvolErrors = 0
    if (-not $SkipSysvolScan) {
        foreach ($hit in @(Get-GPOCpassword -GpoId @($inventory | ForEach-Object { $_.Id }) -Domain $Domain -Server $Server)) {
            if ($hit.ReadError) { $sysvolErrors++; continue }
            if (-not $cpasswordByGpo.ContainsKey($hit.GpoId)) { $cpasswordByGpo[$hit.GpoId] = [System.Collections.Generic.List[string]]::new() }
            $cpasswordByGpo[$hit.GpoId].Add($hit.File)
        }
        if ($sysvolErrors -gt 0) { Write-Warning "SYSVOL scan: $sysvolErrors GPO folder(s) could not be read, the cpassword check is incomplete." }
    }
    $settingsById = @{}
    $registryErrors = 0
    $registryValueCount = 0
    if (-not $SkipRegistryPol) {
        $policiesPath = '\\{0}\SYSVOL\{1}\Policies' -f $Server.Trim(), $Domain.Trim()
        $readableIds = @($inventory | Where-Object { $reportInfoById[$_.Id] -and -not $reportInfoById[$_.Id].Error } | ForEach-Object { $_.Id })
        foreach ($result in @(Get-GPORegistryRowBatch -GpoId $readableIds -PoliciesPath $policiesPath -Credential $Credential -ThrottleLimit $ThrottleLimit)) {
            if ($result.Error) {
                $registryErrors++
                Write-Warning "Registry values of '$($nameById[$result.GpoId])' could not be read: $($result.Error)"
                continue
            }
            $registryValueCount += @($result.Row).Count
            $info = $reportInfoById[$result.GpoId]
            $info.Settings = @($info.Settings) + @($result.Row)
        }
    }
    foreach ($gpo in $inventory) {
        $info = $reportInfoById[$gpo.Id]
        if ($info -and -not $info.Error) { $settingsById[$gpo.Id] = @($info.Settings) }
    }
    $conflicts = @(Get-GPOSettingConflict -EffectiveOrder $effective -SettingsByGpoId $settingsById)
    $wmiFilters = @()
    if (@($inventory | Where-Object { $_.WmiFilterName }).Count -gt 0) {
        try {
            $wmiFilters = @(Get-GPOWmiFilterInventory @common)
        } catch {
            Write-Warning "The WMI filters could not be read, WmiFilters.csv is incomplete: $($_.Exception.Message)"
        }
    }
    & $step 6 'Security checks, registry values and setting conflicts' ('{0} cpassword hit(s){1}, {2} registry value(s){3}, {4} conflict(s)' -f
        $cpasswordByGpo.Count, $(if ($SkipSysvolScan) { ' (skipped)' } else { '' }), $registryValueCount,
        $(if ($SkipRegistryPol) { ' (skipped)' } elseif ($registryErrors) { " ($registryErrors GPO(s) unreadable)" } else { '' }), $conflicts.Count)

    Write-Verbose 'Rendering pages'
    $pageById = @{}
    $findingCountById = @{}
    $allFindings = [System.Collections.Generic.List[object]]::new()
    foreach ($gpo in $inventory) {
        $info = $reportInfoById[$gpo.Id]
        $baseName = if ($info) { $info.BaseName } else { ConvertTo-SafeFileName -Name $gpo.DisplayName -Id $gpo.Id }
        $gpoLinks = @($linkRows | Where-Object { $_.GpoId -eq $gpo.Id })
        $reportRelative = if ($info -and $info.HtmlFile) { "../Reports/$($info.HtmlFile)" } else { $null }

        $cpasswordFiles = @(if ($cpasswordByGpo.ContainsKey($gpo.Id)) { $cpasswordByGpo[$gpo.Id].ToArray() })
        $gpoFindings = @(Get-GPOFinding -Gpo $gpo -LinkRow $gpoLinks -ReportInfo $info -CpasswordFile $cpasswordFiles `
                -StaleAfterDays $StaleAfterDays -RequireComment:$RequireComment -DomainSid $DomainSid)
        $findingCountById[$gpo.Id] = $gpoFindings.Count
        foreach ($f in $gpoFindings) {
            $allFindings.Add([pscustomobject]@{ GpoId = $gpo.Id; GpoName = $gpo.DisplayName; Code = $f.Code; Text = $f.Text })
        }

        $html = New-GPODocumentPage -Gpo $gpo -DomainName $domainName -LinkRow $gpoLinks -ReportInfo $info `
            -Metadata $metadata[$gpo.Id.ToLowerInvariant()] -Backup $backupById[$gpo.Id] -ChangeLog $changeLog `
            -ReportRelativePath $reportRelative -Finding $gpoFindings -CustomerName $CustomerName
        Write-Utf8File -Path (Join-Path $pagePath "$baseName.html") -Content $html
        $pageById[$gpo.Id] = "GPOs/$baseName.html"
    }

    # Links that point to a GPO that no longer exists (dangling links on OUs, domain or sites).
    $knownIds = @{}
    foreach ($gpo in $inventory) { $knownIds[$gpo.Id] = $true }
    foreach ($row in $linkRows) {
        if (-not $knownIds.ContainsKey($row.GpoId)) {
            $allFindings.Add([pscustomobject]@{
                    GpoId   = $row.GpoId; GpoName = '(unbekannte GPO)'; Code = 'DanglingLink'
                    Text    = ((Get-GPOText).FindDanglingLink -f (ConvertTo-HtmlText $row.GpoId), (ConvertTo-HtmlText $row.Target))
                })
        }
    }

    $benchmarkSummary = ''
    $benchmarkRun = $null
    $benchmarkError = ''
    if ($Benchmark) {
        Write-Verbose 'Rating the hardening against the benchmark profiles'
        try {
            $benchmarkRun = Invoke-GPOBenchmarkForRun -RunPath $runPath -Domain $Domain -Server $Server -CustomerName $CustomerName -Inventory $inventory -EffectiveOrder $effective `
                -Container $containers -SettingsById $settingsById -WmiFilter $wmiFilters -Profile $BenchmarkProfile -Computer $BenchmarkComputer -TargetOu $BenchmarkTargetOu -Recurse:$BenchmarkRecurse `
                -BaselinePath $BaselinePath -BaselineName $BaselineName -CatalogPath $CatalogPath -DeviationFile $DeviationFile -EvaluateWmi:$EvaluateWmiFilter -Language $Language
            $benchmarkSummary = $benchmarkRun.Summary
        } catch {
            $benchmarkError = [string]$_.Exception.Message
            Write-Warning "The security benchmark failed and was skipped: $benchmarkError"
        }
    }

    $indexPath = Join-Path $runPath 'index.html'
    $delegations = @(Get-GPODelegationRow -Inventory $inventory -DomainSid $DomainSid)
    $backupRelative = if ($backupById.Count) { 'Backup\' } else { $null }
    Write-Utf8File -Path $indexPath -Content (New-GPOIndexPage -DomainName $domainName -Inventory $inventory `
            -Container $containers -EffectiveOrder $effective -ChangeLog $changeLog -PageById $pageById `
            -FindingCountById $findingCountById -Finding $allFindings.ToArray() -BackupRelativePath $backupRelative -RunInfo $RunInfo `
            -Conflict $conflicts -Delegation $delegations -CustomerName $CustomerName -NoNativeReport:$SkipHtmlReports -BenchmarkSummary $benchmarkSummary)
    Write-CsvFile -Path (Join-Path $runPath 'Delegations.csv') -InputObject $delegations
    Write-CsvFile -Path (Join-Path $runPath 'Findings.csv') -InputObject @(
        $allFindings | Select-Object GpoId, GpoName, Code,
        @{ Name = 'Finding'; Expression = { [System.Net.WebUtility]::HtmlDecode($_.Text) } }
    )
    Write-CsvFile -Path (Join-Path $runPath 'Conflicts.csv') -InputObject $conflicts

    Write-CsvFile -Path (Join-Path $runPath 'Inventory.csv') -InputObject @(
        $inventory | Select-Object Id, DisplayName, Description, Status, CreationTime, ModificationTime, Owner,
        WmiFilterName, WmiFilterId, ComputerVersionAD, ComputerVersionSysvol, UserVersionAD, UserVersionSysvol,
        @{ Name = 'SecurityFiltering'; Expression = { @($_.SecurityFiltering) -join ', ' } }
    )
    Write-CsvFile -Path (Join-Path $runPath 'Permissions.csv') -InputObject @(
        foreach ($gpo in $inventory) {
            if (-not $gpo.PSObject.Properties['Permissions'] -or -not $gpo.Permissions) { continue }
            foreach ($permission in @($gpo.Permissions)) {
                [pscustomobject]@{
                    GpoId = $gpo.Id; GpoName = $gpo.DisplayName; Sid = $permission.Sid; Name = $permission.Name
                    Domain = $permission.Domain; TrusteeType = $permission.TrusteeType; Permission = $permission.Permission
                    Denied = $permission.Denied; Inherited = $permission.Inherited
                }
            }
        })
    Write-CsvFile -Path (Join-Path $runPath 'WmiFilters.csv') -InputObject @(
        foreach ($filter in $wmiFilters) {
            $number = 0
            foreach ($rule in @($filter.Rule)) {
                $number++
                [pscustomobject]@{ FilterId = $filter.Id; Name = $filter.Name; Description = $filter.Description; Rule = $number; Namespace = $rule.Namespace; Query = $rule.Query }
            }
        })
    Write-CsvFile -Path (Join-Path $runPath 'Links.csv') -InputObject $linkRows
    Write-CsvFile -Path (Join-Path $runPath 'LinkTargets.csv') -InputObject @(
        $containers | Select-Object Scope, Name, DistinguishedName,
        @{ Name = 'BlockInheritance'; Expression = { $_.BlockInheritance } },
        @{ Name = 'LinkCount'; Expression = { @($_.Links).Count } }
    )
    Write-CsvFile -Path (Join-Path $runPath 'EffectivePolicy.csv') -InputObject $effective
    $settingRows = foreach ($gpo in $inventory) {
        $info = $reportInfoById[$gpo.Id]
        if ($info) {
            foreach ($s in $info.Settings) {
                [pscustomobject]@{
                    GpoId = $gpo.Id; GpoName = $gpo.DisplayName; Scope = $s.Scope; Category = $s.Category
                    Extension = $s.Extension; Setting = $s.Setting; Value = $s.Value; Comment = $s.Comment
                }
            }
        }
    }
    Write-CsvFile -Path (Join-Path $runPath 'Settings.csv') -InputObject @($settingRows)
    Write-CsvFile -Path (Join-Path $runPath 'RegistryValues.csv') -InputObject @(
        foreach ($gpo in $inventory) {
            $info = $reportInfoById[$gpo.Id]
            if (-not $info) { continue }
            foreach ($s in @($info.Settings | Where-Object { $_.Extension -eq 'registry.pol' })) {
                [pscustomobject]@{
                    GpoId = $gpo.Id; GpoName = $gpo.DisplayName; Scope = $s.Scope; Hive = $s.RegHive; Key = $s.RegKey
                    ValueName = $s.RegValueName; Type = $s.RegType; Data = $s.RegData
                }
            }
        })

    $unlinkedCount = @($allFindings | Where-Object { $_.Code -eq 'Unlinked' }).Count
    $summaryTimings = [ordered]@{}
    foreach ($key in $timings.Keys) { $summaryTimings[$key] = $timings[$key] }
    $summaryTimings['Writing pages and CSV files'] = [math]::Round($clock.Elapsed.TotalSeconds - $lastTick.Seconds, 1)
    $summary = [ordered]@{
        Tool           = 'GPODocumentation'
        Version        = [string]$ExecutionContext.SessionState.Module.Version
        Generated      = (Get-Date).ToString('o')
        Run            = Split-Path -Path $runPath -Leaf
        Domain         = $domainName
        Forest         = $Forest
        NetBiosName    = $NetBiosName
        DomainController = $Server
        CustomerName   = $CustomerName
        DurationSeconds = [math]::Round($clock.Elapsed.TotalSeconds, 1)
        Timings        = $summaryTimings
        Counts         = [ordered]@{
            Gpos        = $inventory.Count
            LinkTargets = $containers.Count
            Links       = $linkRows.Count
            Unlinked    = $unlinkedCount
            Findings    = $allFindings.Count
            Conflicts   = $conflicts.Count
            DelegatedIdentities = $delegations.Count
            Changes     = @($changes).Count
        }
        FindingsByCode = [ordered]@{}
        Findings       = @($allFindings | ForEach-Object {
                [ordered]@{ Code = $_.Code; Gpo = $_.GpoName; GpoId = $_.GpoId; Finding = [System.Net.WebUtility]::HtmlDecode($_.Text) }
            })
    }
    foreach ($group in ($allFindings | Group-Object Code | Sort-Object Name)) { $summary.FindingsByCode[$group.Name] = $group.Count }
    if ($benchmarkRun) {
        $summary['Benchmark'] = @($benchmarkRun.Assessment.Score | Where-Object { $_.Category -eq '(All)' } | ForEach-Object {
                [ordered]@{
                    Target = $_.Target; Role = $_.Role; Profile = $_.Profile; Checks = $_.Checks; Pass = $_.Pass; Fail = $_.Fail
                    NotConfigured = $_.NotConfigured; Accepted = $_.Accepted; Score = $_.Score; ScoreConfigured = $_.ScoreConfigured; Grade = $_.Grade
                }
            })
    } elseif ($Benchmark) {
        $summary['BenchmarkError'] = $benchmarkError
    }
    Write-Utf8File -Path (Join-Path $runPath 'Summary.json') -Content ($summary | ConvertTo-Json -Depth 6)
    & $step 7 'Writing pages, CSV files, Summary.json and manifest' ('{0} GPO pages' -f $pageById.Count)

    $manifestPath = Write-GPORunManifest -RunPath $runPath
    if ($KeepRuns -ge 2) { $null = Remove-GPOOldRun -DomainPath $DomainRoot -Keep $KeepRuns -Confirm:$false }

    $resultObject = [pscustomobject]@{
        Domain        = $domainName
        RunPath       = $runPath
        IndexPath     = $indexPath
        GpoCount      = $inventory.Count
        ChangeCount   = @($changes).Count
        FindingCount  = $allFindings.Count
        Findings      = @($allFindings | ForEach-Object {
                [pscustomobject]@{ GpoName = $_.GpoName; Code = $_.Code; Finding = [System.Net.WebUtility]::HtmlDecode($_.Text); GpoId = $_.GpoId }
            })
        Changes       = @($changes)
        Forest        = $Forest
        DomainController = $Server
        ConflictCount = $conflicts.Count
        BenchmarkPath = $(if ($benchmarkRun) { $benchmarkRun.Files.Html } else { $null })
        BenchmarkError = $(if ($Benchmark -and -not $benchmarkRun) { $benchmarkError } else { $null })
        Benchmark     = @(if ($benchmarkRun) { $benchmarkRun.Assessment.Score | Where-Object { $_.Category -eq '(All)' } | Select-Object Target, Role, Profile, Checks, Pass, Fail, NotConfigured, Accepted, Score, ScoreConfigured, Grade })
        ChangeLogPath = $changeLogPath
        MetadataPath  = $metadataPath
        SnapshotPath  = $snapshotFile
        ManifestPath  = $manifestPath
        DurationSeconds = [math]::Round($clock.Elapsed.TotalSeconds, 1)
    }
    # Compact default display; the full object (including Findings) is available with Format-List * or Select-Object *.
    $displaySet = [System.Management.Automation.PSPropertySet]::new('DefaultDisplayPropertySet',
        [string[]]('Domain', 'RunPath', 'IndexPath', 'GpoCount', 'FindingCount', 'ConflictCount', 'ChangeCount', 'DurationSeconds'))
    $resultObject | Add-Member -MemberType MemberSet -Name PSStandardMembers -Value ([System.Management.Automation.PSMemberInfo[]]@($displaySet))
    $resultObject
}

#endregion

#region Security benchmark

# Statuses of a check: Pass, Fail (configured, but not as expected), NotConfigured (no applying GPO sets it) and Accepted
# (deviation with a documented justification). A check of another server role is not evaluated at all.
$script:BenchmarkWeight = @{ High = 3; Medium = 2; Low = 1 }
$script:BenchmarkOperator = @('Equals', 'NotEquals', 'AtLeast', 'AtMost', 'Between', 'OneOf', 'NotEmpty', 'Empty', 'Contains',
    'MembersEmpty', 'MembersOnly', 'MembersInclude', 'MembersExclude', 'MembersExact', 'AuditFlags')
$script:BenchmarkMatchType = @('Registry', 'Account', 'SysAccess', 'Right', 'Audit', 'Service')
$script:BenchmarkRole = @('DomainController', 'MemberServer')
$script:WellKnownSid = @{
    'S-1-1-0' = 'Everyone'; 'S-1-5-11' = 'Authenticated Users'; 'S-1-5-9' = 'Enterprise Domain Controllers'; 'S-1-5-6' = 'SERVICE'
    'S-1-5-19' = 'LOCAL SERVICE'; 'S-1-5-20' = 'NETWORK SERVICE'; 'S-1-5-18' = 'SYSTEM'; 'S-1-5-113' = 'Local account'
    'S-1-5-114' = 'Local account and member of Administrators'; 'S-1-5-32-544' = 'Administrators'; 'S-1-5-32-545' = 'Users'
    'S-1-5-32-546' = 'Guests'; 'S-1-5-32-549' = 'Server Operators'; 'S-1-5-32-550' = 'Print Operators'; 'S-1-5-32-551' = 'Backup Operators'
    'S-1-0-0' = 'Nobody'; 'S-1-2-0' = 'Local'; 'S-1-2-1' = 'Console Logon'; 'S-1-3-0' = 'Creator Owner'; 'S-1-3-1' = 'Creator Group'
    'S-1-5-1' = 'Dialup'; 'S-1-5-2' = 'Network'; 'S-1-5-3' = 'Batch'; 'S-1-5-4' = 'Interactive'; 'S-1-5-7' = 'Anonymous Logon'
    'S-1-5-8' = 'Proxy'; 'S-1-5-10' = 'Self'; 'S-1-5-12' = 'Restricted Code'; 'S-1-5-13' = 'Terminal Server User'
    'S-1-5-14' = 'Remote Interactive Logon'; 'S-1-5-15' = 'This Organization'; 'S-1-5-17' = 'IUSR'; 'S-1-5-1000' = 'Other Organization'
    'S-1-5-32' = 'BUILTIN'; 'S-1-5-64-10' = 'NTLM Authentication'; 'S-1-5-64-14' = 'SChannel Authentication'
    'S-1-5-64-21' = 'Digest Authentication'; 'S-1-5-80-0' = 'All Services'; 'S-1-5-83-0' = 'NT VIRTUAL MACHINE\Virtual Machines'
    'S-1-5-90-0' = 'Window Manager Group'; 'S-1-16-4096' = 'Low Mandatory Level'; 'S-1-16-8192' = 'Medium Mandatory Level'
    'S-1-16-12288' = 'High Mandatory Level'; 'S-1-16-16384' = 'System Mandatory Level'
    'S-1-5-32-547' = 'Power Users'; 'S-1-5-32-548' = 'Account Operators'; 'S-1-5-32-552' = 'Replicators'
    'S-1-5-32-554' = 'Pre-Windows 2000 Compatible Access'; 'S-1-5-32-555' = 'Remote Desktop Users'
    'S-1-5-32-556' = 'Network Configuration Operators'; 'S-1-5-32-557' = 'Incoming Forest Trust Builders'
    'S-1-5-32-558' = 'Performance Monitor Users'; 'S-1-5-32-559' = 'Performance Log Users'
    'S-1-5-32-560' = 'Windows Authorization Access Group'; 'S-1-5-32-561' = 'Terminal Server License Servers'
    'S-1-5-32-562' = 'Distributed COM Users'; 'S-1-5-32-568' = 'IIS_IUSRS'; 'S-1-5-32-569' = 'Cryptographic Operators'
    'S-1-5-32-573' = 'Event Log Readers'; 'S-1-5-32-574' = 'Certificate Service DCOM Access'; 'S-1-5-32-575' = 'RDS Remote Access Servers'
    'S-1-5-32-576' = 'RDS Endpoint Servers'; 'S-1-5-32-577' = 'RDS Management Servers'; 'S-1-5-32-578' = 'Hyper-V Administrators'
    'S-1-5-32-579' = 'Access Control Assistance Operators'; 'S-1-5-32-580' = 'Remote Management Users'
    'S-1-5-32-581' = 'System Managed Accounts Group'; 'S-1-5-32-582' = 'Storage Replica Administrators'
}
# Names of domain SIDs (S-1-5-21-...-RID); a catalog pattern such as "*-512" matches the RID in any domain.
$script:DomainRidName = @{
    498 = 'Enterprise Read-only Domain Controllers'; 500 = 'Administrator'; 501 = 'Guest'; 502 = 'krbtgt'; 512 = 'Domain Admins'
    513 = 'Domain Users'; 514 = 'Domain Guests'; 515 = 'Domain Computers'; 516 = 'Domain Controllers'; 517 = 'Cert Publishers'
    518 = 'Schema Admins'; 519 = 'Enterprise Admins'; 520 = 'Group Policy Creator Owners'; 521 = 'Read-only Domain Controllers'
    522 = 'Cloneable Domain Controllers'; 525 = 'Protected Users'; 526 = 'Key Admins'; 527 = 'Enterprise Key Admins'
    553 = 'RAS and IAS Servers'; 571 = 'Allowed RODC Password Replication Group'; 572 = 'Denied RODC Password Replication Group'
}

function ConvertFrom-GPOSettingValue {
    # Splits the flat value of a setting row ("a=1; b=2") into Key/Value pairs; repeated keys stay in their order.
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([AllowEmptyString()][AllowNull()][string]$Value)

    if ([string]::IsNullOrEmpty($Value)) { return }
    foreach ($part in ($Value -split '; ')) {
        $index = $part.IndexOf('=')
        if ($index -lt 1) { continue }
        [pscustomobject]@{ Key = $part.Substring(0, $index); Value = $part.Substring($index + 1) }
    }
}

function ConvertTo-GPOBenchmarkNumber {
    # Numbers, booleans and numeric text become [int64] (true = 1); anything else is $null.
    [CmdletBinding()]
    param([AllowNull()]$Value)

    if ($null -eq $Value) { return $null }
    if ($Value -is [bool]) { return [int64]$Value }
    if ($Value -is [int] -or $Value -is [long] -or $Value -is [int64] -or $Value -is [double]) { return [int64]$Value }
    $text = ([string]$Value).Trim()
    if ($text.Length -ge 2 -and $text.StartsWith('"') -and $text.EndsWith('"')) { $text = $text.Substring(1, $text.Length - 2).Trim() }
    if ($text -eq 'true') { return [int64]1 }
    if ($text -eq 'false') { return [int64]0 }
    $number = [int64]0
    if ([int64]::TryParse($text, [System.Globalization.NumberStyles]::Integer, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$number)) { return $number }
    $null
}

function Get-GPOSidDisplayName {
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Sid)

    if ($script:WellKnownSid.ContainsKey($Sid)) { return $script:WellKnownSid[$Sid] }
    if ($Sid -match '^(?:\*|S-1-5-21-\d+-\d+-\d+)?-(?<rid>\d+)$' -and $script:DomainRidName.ContainsKey([int]$Matches['rid'])) {
        return $script:DomainRidName[[int]$Matches['rid']]
    }
    $Sid
}

function ConvertTo-GPOPortableSid {
    # Domain SIDs with a built-in RID (below 1000, such as Domain Admins) become "*-RID", so a catalog also fits another domain.
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Sid)

    if ($Sid -match '^S-1-5-21-\d+-\d+-\d+-(?<rid>\d+)$' -and [int]$Matches['rid'] -lt 1000) { return '*-' + $Matches['rid'] }
    $Sid
}

function Test-GPOSidMatch {
    # A pattern is an exact SID or "*-512" (any SID ending in -512, for example Domain Admins of any domain).
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)][string]$Sid, [AllowEmptyCollection()][string[]]$Pattern = @())

    foreach ($entry in $Pattern) {
        if ($entry.StartsWith('*')) {
            if ($Sid.EndsWith($entry.Substring(1), [System.StringComparison]::OrdinalIgnoreCase)) { return $true }
        } elseif ($Sid -eq $entry) { return $true }
    }
    $false
}

function New-GPOBenchmarkSetting {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$Key,
        [Parameter(Mandatory)][string]$Kind,
        [AllowNull()]$Value,
        [string[]]$Member = @(),
        [string[]]$MemberName = @(),
        [string]$Display = ''
    )

    [pscustomobject]@{ Key = $Key; Kind = $Kind; Value = $Value; Members = @($Member); MemberNames = @($MemberName); Display = $Display }
}

function ConvertTo-GPOBenchmarkSetting {
    <#
    .SYNOPSIS
        Turns a setting row of a GPO (Settings.csv or Get-GPOSettingRow) into a normalized, language independent setting.
    .DESCRIPTION
        Only settings that a benchmark can test are returned: registry values (registry.pol and security options with a
        registry key), account and Kerberos policy, other system access settings, user rights (with the member SIDs),
        advanced audit policy (by subcategory GUID) and system service start mode. The key identifies the setting
        (for example reg:hklm\system\currentcontrolset\control\lsa\nolmhash), so the display language of the GPMC does not matter.
    .PARAMETER Row
        Setting row with Category, Setting and Value.
    .OUTPUTS
        System.Management.Automation.PSCustomObject with Key, Kind, Value, Members, MemberNames, Display
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory, ValueFromPipeline)][object]$Row)

    process {
        $setting = [string]$Row.Setting
        $text = [string]$Row.Value
        $category = [string]$Row.Category

        if ($category -eq 'Registry-Werte') {
            $match = [regex]::Match($text, '^(REG_[A-Z_]+) = (.*)$', [System.Text.RegularExpressions.RegexOptions]::Singleline)
            if (-not $match.Success -or -not $setting.StartsWith('HKLM\', [System.StringComparison]::OrdinalIgnoreCase)) { return }
            $type = $match.Groups[1].Value
            # REG_NONE only creates an empty key (for example SystemCertificates\EFS\CRLs); there is no value to test.
            if ($type -eq 'REG_NONE') { return }
            $value = $match.Groups[2].Value
            if ($type -in 'REG_DWORD', 'REG_QWORD') {
                $value = ConvertTo-GPOBenchmarkNumber $value
                if ($null -eq $value) { return }
            }
            New-GPOBenchmarkSetting -Key ('reg:' + $setting.ToLowerInvariant()) -Kind 'Registry' -Value $value -Display $setting
            return
        }
        if ($category -ne 'Sicherheitseinstellungen') { return }

        $pair = @(ConvertFrom-GPOSettingValue -Value $text)
        $first = {
            param($name)
            $hit = @($pair | Where-Object { $_.Key -eq $name })
            if ($hit.Count -gt 0) { $hit[$hit.Count - 1].Value } else { $null }
        }
        $number = & $first 'SettingNumber'
        $boolean = & $first 'SettingBoolean'
        $string = & $first 'SettingString'
        $typed = if ($null -ne $number) { ConvertTo-GPOBenchmarkNumber $number } elseif ($null -ne $boolean) { ConvertTo-GPOBenchmarkNumber $boolean } else { $string }

        $keyName = & $first 'KeyName'
        if (-not $keyName -and $setting -match '^MACHINE\\') { $keyName = $setting }
        if ($keyName) {
            $path = 'hklm\' + ($keyName -replace '^MACHINE\\', '')
            New-GPOBenchmarkSetting -Key ('reg:' + $path.ToLowerInvariant()) -Kind 'Registry' -Value $typed -Display $path
            return
        }
        $accessName = & $first 'SystemAccessPolicyName'
        if ($accessName) {
            New-GPOBenchmarkSetting -Key ('sys:' + $accessName.ToLowerInvariant()) -Kind 'SysAccess' -Value $typed -Display $accessName
            return
        }
        if ((& $first 'Type') -in 'Password', 'Account Lockout', 'Kerberos' -and $null -ne $typed) {
            New-GPOBenchmarkSetting -Key ('account:' + $setting.ToLowerInvariant()) -Kind 'Account' -Value $typed -Display $setting
            return
        }
        if ($setting -match '^Se[A-Za-z]+(Privilege|Right)$') {
            $sid = @($pair | Where-Object { $_.Key -eq 'Member/SID' } | ForEach-Object { $_.Value })
            $name = @($pair | Where-Object { $_.Key -eq 'Member/Name' } | ForEach-Object { $_.Value })
            New-GPOBenchmarkSetting -Key ('right:' + $setting.ToLowerInvariant()) -Kind 'Right' -Value ($sid -join ',') -Member $sid -MemberName $name -Display $setting
            return
        }
        if ($setting -like 'AuditSetting:*') {
            $guid = & $first 'SubcategoryGuid'
            $audit = ConvertTo-GPOBenchmarkNumber (& $first 'SettingValue')
            if ($guid -and $null -ne $audit) {
                New-GPOBenchmarkSetting -Key ('audit:' + $guid.ToLowerInvariant()) -Kind 'Audit' -Value $audit -Display $setting
            }
            return
        }
        $startup = & $first 'StartupMode'
        if ($startup) {
            New-GPOBenchmarkSetting -Key ('service:' + $setting.ToLowerInvariant()) -Kind 'Service' -Value $startup -Display $setting
        }
    }
}

function Get-GPOBenchmarkEffectiveSetting {
    <#
    .SYNOPSIS
        Computes the effective value of every testable setting for one target from the GPOs that apply to it.
    .DESCRIPTION
        The GPOs are processed in precedence order (1 first); the first GPO that defines a setting wins and the
        others are listed as overridden. A GPO with the state Conditional (WMI filter or security filtering not
        evaluated) marks the setting as Conditional. Only the computer configuration is used.
    .PARAMETER Policy
        Rows of Get-GPOAppliedPolicy (GpoId, GpoName, Precedence, State, LinkedAt).
    .PARAMETER SettingsByGpoId
        Hashtable: GPO id (lower case) to the setting rows of the GPO.
    .PARAMETER OnlyLinkedAt
        Only consider GPOs linked at this distinguished name (account policies of a domain controller count only from the domain).
    .OUTPUTS
        System.Collections.Hashtable (key to setting)
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Policy,
        [Parameter(Mandatory)][hashtable]$SettingsByGpoId,
        [string]$OnlyLinkedAt
    )

    $map = @{}
    foreach ($row in @($Policy | Where-Object { $_.State -ne 'NotApplied' } | Sort-Object { [int]$_.Precedence })) {
        if ($OnlyLinkedAt -and [string]$row.LinkedAt -ne $OnlyLinkedAt) { continue }
        $id = ([string]$row.GpoId).ToLowerInvariant()
        if (-not $SettingsByGpoId.ContainsKey($id)) { continue }
        foreach ($setting in @($SettingsByGpoId[$id] | Where-Object { $_.Scope -eq 'Computer' } | ConvertTo-GPOBenchmarkSetting)) {
            if ($map.ContainsKey($setting.Key)) {
                [void]$map[$setting.Key].Overridden.Add([string]$row.GpoName)
                continue
            }
            $map[$setting.Key] = [pscustomobject]@{
                Key = $setting.Key; Kind = $setting.Kind; Value = $setting.Value; Members = $setting.Members; MemberNames = $setting.MemberNames
                Display = $setting.Display; GpoId = $id; GpoName = [string]$row.GpoName; Precedence = [int]$row.Precedence
                Conditional = [bool]($row.State -eq 'Conditional'); Overridden = [System.Collections.Generic.List[string]]::new()
            }
        }
    }
    $map
}

function Test-GPOBenchmarkEqual {
    [CmdletBinding()]
    [OutputType([bool])]
    param([AllowNull()]$Actual, [AllowNull()]$Expected)

    $a = ConvertTo-GPOBenchmarkNumber $Actual
    $e = ConvertTo-GPOBenchmarkNumber $Expected
    if ($null -ne $a -and $null -ne $e) { return [bool]($a -eq $e) }
    [string]::Equals(([string]$Actual).Trim().Trim('"'), ([string]$Expected).Trim().Trim('"'), [System.StringComparison]::OrdinalIgnoreCase)
}

function Get-GPOBenchmarkAuditText {
    [CmdletBinding()]
    [OutputType([string])]
    param([AllowNull()]$Value)

    switch (ConvertTo-GPOBenchmarkNumber $Value) {
        0 { 'No auditing' }
        1 { 'Success' }
        2 { 'Failure' }
        3 { 'Success and Failure' }
        default { [string]$Value }
    }
}

function Test-GPOBenchmarkExpectation {
    <#
    .SYNOPSIS
        Compares the effective setting of a target with the expectation of a check.
    .DESCRIPTION
        Operators: Equals, NotEquals, AtLeast (AllowZero: 0 also passes), AtMost (NotZero: 0 fails), Between (Min, Max),
        OneOf (Values), NotEmpty, Empty, Contains (all Values appear in the text), MembersEmpty ("No one"), MembersOnly
        (every member matches Allowed), MembersInclude (every Required entry is a member), MembersExact (members and
        Allowed are the same set) and AuditFlags (the audit setting includes Success, Failure or SuccessAndFailure).
        SID patterns may start with * to match any SID with that ending (for example *-512 for Domain Admins).
    .PARAMETER Expect
        Expectation with Operator, Value, Values, Min, Max, AllowZero, NotZero, Allowed and Required.
    .PARAMETER Setting
        Effective setting (Get-GPOBenchmarkEffectiveSetting).
    .OUTPUTS
        System.Management.Automation.PSCustomObject with Pass, Expected and Actual (text)
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][pscustomobject]$Expect,
        [Parameter(Mandatory)][pscustomobject]$Setting
    )

    $operator = [string]$Expect.Operator
    $actual = $Setting.Value
    $number = ConvertTo-GPOBenchmarkNumber $actual
    $members = @($Setting.Members)
    $memberText = {
        param($sidList)
        if (@($sidList).Count -eq 0) { 'No one' } else { (@($sidList | ForEach-Object { Get-GPOSidDisplayName -Sid $_ }) -join ', ') }
    }
    $allowedText = if (@($Expect.Allowed).Count -gt 0) { & $memberText @($Expect.Allowed) } else { '' }

    $actualText = switch ($Setting.Kind) {
        'Right' { & $memberText $members }
        'Audit' { Get-GPOBenchmarkAuditText -Value $actual }
        default { [string]$actual }
    }
    if ($actualText.Length -gt 300) { $actualText = $actualText.Substring(0, 300) + '...' }

    $pass = $false
    $expected = ''
    switch ($operator) {
        'Equals' {
            $pass = Test-GPOBenchmarkEqual -Actual $actual -Expected $Expect.Value
            $expected = '= {0}' -f $(if ($Setting.Kind -eq 'Audit') { Get-GPOBenchmarkAuditText -Value $Expect.Value } else { [string]$Expect.Value })
        }
        'NotEquals' {
            $pass = -not (Test-GPOBenchmarkEqual -Actual $actual -Expected $Expect.Value)
            $expected = '<> {0}' -f [string]$Expect.Value
        }
        'AtLeast' {
            $pass = [bool]($null -ne $number -and ($number -ge (ConvertTo-GPOBenchmarkNumber $Expect.Value) -or ($Expect.AllowZero -and $number -le 0)))
            $expected = '>= {0}{1}' -f [string]$Expect.Value, $(if ($Expect.AllowZero) { ' (or 0 = no limit)' } else { '' })
        }
        'AtMost' {
            $pass = [bool]($null -ne $number -and $number -le (ConvertTo-GPOBenchmarkNumber $Expect.Value) -and -not ($Expect.NotZero -and $number -eq 0))
            $expected = '<= {0}{1}' -f [string]$Expect.Value, $(if ($Expect.NotZero) { ' (not 0)' } else { '' })
        }
        'Between' {
            $pass = [bool]($null -ne $number -and $number -ge (ConvertTo-GPOBenchmarkNumber $Expect.Min) -and $number -le (ConvertTo-GPOBenchmarkNumber $Expect.Max))
            $expected = '{0} to {1}' -f [string]$Expect.Min, [string]$Expect.Max
        }
        'OneOf' {
            $pass = [bool](@($Expect.Values | Where-Object { Test-GPOBenchmarkEqual -Actual $actual -Expected $_ }).Count -gt 0)
            $expected = 'one of: {0}' -f (@($Expect.Values) -join ', ')
        }
        'NotEmpty' {
            $pass = -not [string]::IsNullOrWhiteSpace([string]$actual)
            $expected = 'not empty'
        }
        'Empty' {
            $pass = [string]::IsNullOrWhiteSpace([string]$actual)
            $expected = 'empty'
        }
        'Contains' {
            $text = [string]$actual
            $pass = [bool](@($Expect.Values | Where-Object { $text.IndexOf([string]$_, [System.StringComparison]::OrdinalIgnoreCase) -lt 0 }).Count -eq 0)
            $expected = 'contains: {0}' -f (@($Expect.Values) -join ', ')
        }
        'MembersEmpty' {
            $pass = $members.Count -eq 0
            $expected = 'No one'
        }
        'MembersOnly' {
            $pass = [bool](@($members | Where-Object { -not (Test-GPOSidMatch -Sid $_ -Pattern @($Expect.Allowed)) }).Count -eq 0)
            $expected = 'only: {0}' -f $allowedText
        }
        'MembersInclude' {
            $required = @($Expect.Required)
            $pass = $true
            foreach ($entry in $required) {
                $found = $false
                foreach ($member in $members) { if (Test-GPOSidMatch -Sid $member -Pattern @($entry)) { $found = $true } }
                if (-not $found) { $pass = $false }
            }
            $expected = 'includes: {0}' -f (& $memberText $required)
        }
        'MembersExclude' {
            $forbidden = @($Expect.Forbidden)
            $pass = [bool](@($members | Where-Object { Test-GPOSidMatch -Sid $_ -Pattern $forbidden }).Count -eq 0)
            $expected = 'none of: {0}' -f (& $memberText $forbidden)
        }
        'MembersExact' {
            $pass = [bool](@($members | Where-Object { -not (Test-GPOSidMatch -Sid $_ -Pattern @($Expect.Allowed)) }).Count -eq 0)
            foreach ($entry in @($Expect.Allowed)) {
                $found = $false
                foreach ($member in $members) { if (Test-GPOSidMatch -Sid $member -Pattern @($entry)) { $found = $true } }
                if (-not $found) { $pass = $false }
            }
            $expected = 'exactly: {0}' -f $allowedText
        }
        'AuditFlags' {
            $need = switch ([string]$Expect.Value) { 'Success' { 1 } 'Failure' { 2 } default { 3 } }
            $pass = [bool]($null -ne $number -and (($number -band $need) -eq $need))
            $expected = 'at least {0}' -f (Get-GPOBenchmarkAuditText -Value $need)
        }
        default { throw "Unknown benchmark operator '$operator'." }
    }
    [pscustomobject]@{ Pass = [bool]$pass; Expected = $expected; Actual = $actualText }
}

$script:BenchmarkFolder = Join-Path $PSScriptRoot 'Benchmarks'
# A profile can fall back to the checks of a lower profile when the rule has no entry of its own (CIS Level 2 includes Level 1).
$script:BenchmarkProfileParent = @{ 'CIS-L2' = 'CIS-L1' }

# Tab completion for -Profile / -BenchmarkProfile (several profiles are comma separated). Only suggests; custom catalogs and imported baselines stay possible.
$script:BenchmarkProfileCompleter = {
    param($commandName, $parameterName, $wordToComplete, $commandAst, $fakeBoundParameters)

    $names = @()
    try {
        $catalogPath = @($fakeBoundParameters['CatalogPath'] | Where-Object { $_ })
        $rules = if ($catalogPath.Count -gt 0) { @(Get-GPOBenchmarkCatalog -Path $catalogPath) } else { @(Get-GPOBenchmarkCatalog) }
        $names = @(Get-GPOBenchmarkProfileName -Rule $rules)
    } catch { $names = @('MS-Baseline', 'CIS-L1', 'CIS-L2', 'STIG', 'BSI') }
    $already = @($fakeBoundParameters[$parameterName])
    $hint = @{
        'MS-Baseline' = 'Microsoft security baseline (default)'; 'CIS-L1' = 'CIS Benchmark Level 1'; 'CIS-L2' = 'CIS Benchmark Level 2 (includes Level 1)'
        'STIG' = 'DISA STIG'; 'BSI' = 'BSI IT-Grundschutz (SYS.1.2.3, APP.2.2) with requirement view'
    }
    foreach ($name in $names) {
        if ($name -like "$($wordToComplete.Trim('"', "'"))*" -and $name -notin $already) {
            $tip = if ($hint.ContainsKey($name)) { $hint[$name] } else { $name }
            [System.Management.Automation.CompletionResult]::new($name, $name, 'ParameterValue', $tip)
        }
    }
}
Register-ArgumentCompleter -CommandName 'Invoke-GPOSecurityBenchmark' -ParameterName 'Profile' -ScriptBlock $script:BenchmarkProfileCompleter
Register-ArgumentCompleter -CommandName 'New-GPODocumentation' -ParameterName 'BenchmarkProfile' -ScriptBlock $script:BenchmarkProfileCompleter

function Get-GPOBenchmarkJsonValue {
    [CmdletBinding()]
    param([AllowNull()]$Object, [Parameter(Mandatory)][string]$Name, $Default = $null)

    if ($null -ne $Object -and $Object.PSObject.Properties[$Name]) { return $Object.$Name }
    $Default
}

function Get-GPOBenchmarkMatchKey {
    # Normalized key of a setting, identical to the keys produced by ConvertTo-GPOBenchmarkSetting.
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)]$Match, [Parameter(Mandatory)][string]$RuleId)

    $type = [string](Get-GPOBenchmarkJsonValue $Match 'Type')
    if ($type -notin $script:BenchmarkMatchType) { throw "Rule '$RuleId': unknown Match.Type '$type' (allowed: $($script:BenchmarkMatchType -join ', '))." }
    $name = [string](Get-GPOBenchmarkJsonValue $Match 'Name')
    switch ($type) {
        'Registry' {
            $hive = [string](Get-GPOBenchmarkJsonValue $Match 'Hive' 'HKLM')
            $key = [string](Get-GPOBenchmarkJsonValue $Match 'Key')
            $valueName = [string](Get-GPOBenchmarkJsonValue $Match 'ValueName')
            if (-not $key) { throw "Rule '$RuleId': Match.Key is required for Registry." }
            $path = if ($valueName) { '{0}\{1}\{2}' -f $hive, $key, $valueName } else { '{0}\{1}' -f $hive, $key }
            return 'reg:' + $path.ToLowerInvariant()
        }
        'Audit' {
            $guid = [string](Get-GPOBenchmarkJsonValue $Match 'Guid')
            if (-not $guid) { throw "Rule '$RuleId': Match.Guid is required for Audit." }
            return 'audit:' + ('{' + $guid.Trim('{', '}') + '}').ToLowerInvariant()
        }
        default {
            if (-not $name) { throw "Rule '$RuleId': Match.Name is required for $type." }
            $prefix = @{ Account = 'account'; SysAccess = 'sys'; Right = 'right'; Service = 'service' }[$type]
            return '{0}:{1}' -f $prefix, $name.ToLowerInvariant()
        }
    }
}

function ConvertTo-GPOBenchmarkExpectation {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)]$Expect, [Parameter(Mandatory)][string]$RuleId)

    $operator = [string](Get-GPOBenchmarkJsonValue $Expect 'Operator')
    if ($operator -notin $script:BenchmarkOperator) { throw "Rule '$RuleId': unknown Operator '$operator' (allowed: $($script:BenchmarkOperator -join ', '))." }
    $profiles = @(Get-GPOBenchmarkJsonValue $Expect 'Profiles' @())
    if ($profiles.Count -eq 0) { throw "Rule '$RuleId': an Expect entry needs at least one profile." }
    [pscustomobject]@{
        Profiles = $profiles; Operator = $operator; Value = (Get-GPOBenchmarkJsonValue $Expect 'Value')
        Values = @(Get-GPOBenchmarkJsonValue $Expect 'Values' @()); Min = (Get-GPOBenchmarkJsonValue $Expect 'Min'); Max = (Get-GPOBenchmarkJsonValue $Expect 'Max')
        AllowZero = [bool](Get-GPOBenchmarkJsonValue $Expect 'AllowZero' $false); NotZero = [bool](Get-GPOBenchmarkJsonValue $Expect 'NotZero' $false)
        Allowed = @(Get-GPOBenchmarkJsonValue $Expect 'Allowed' @()); Required = @(Get-GPOBenchmarkJsonValue $Expect 'Required' @())
        Forbidden = @(Get-GPOBenchmarkJsonValue $Expect 'Forbidden' @())
        Reference = [string](Get-GPOBenchmarkJsonValue $Expect 'Reference' '')
    }
}

function Get-GPOBenchmarkCatalog {
    <#
    .SYNOPSIS
        Loads benchmark catalogs (JSON) into rule objects.
    .DESCRIPTION
        Without -Path the catalogs that ship with the module (Benchmarks folder) are loaded. A catalog is a JSON file
        with a Rules array; each rule has Id, Title, Category, Roles (DomainController, MemberServer), Severity (High, Medium, Low),
        optional DomainLevelOnly, Match (Type Registry, Account, SysAccess, Right, Audit or Service with its keys), Expect
        (entries with Profiles, Operator and the operand) and optional Remediation and Reference. Errors name the rule.
    .PARAMETER Path
        Catalog files or folders with *.json files.
    .OUTPUTS
        System.Management.Automation.PSCustomObject
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([string[]]$Path)

    $files = [System.Collections.Generic.List[string]]::new()
    $sources = if ($Path) { $Path } else { @($script:BenchmarkFolder) }
    foreach ($source in $sources) {
        if (-not (Test-Path -LiteralPath $source)) { throw "The catalog path '$source' does not exist." }
        if ((Get-Item -LiteralPath $source).PSIsContainer) {
            foreach ($file in (Get-ChildItem -LiteralPath $source -Filter '*.json' -File | Sort-Object Name)) { $files.Add($file.FullName) }
        } else {
            $files.Add((Resolve-Path -LiteralPath $source).ProviderPath)
        }
    }
    foreach ($file in $files) {
        try {
            $document = Get-Content -LiteralPath $file -Raw -Encoding UTF8 | ConvertFrom-Json
        } catch {
            throw "The catalog '$file' is not valid JSON: $($_.Exception.Message)"
        }
        $origin = [string](Get-GPOBenchmarkJsonValue $document 'Name' (Split-Path -Path $file -Leaf))
        foreach ($rule in @(Get-GPOBenchmarkJsonValue $document 'Rules' @())) {
            $id = [string](Get-GPOBenchmarkJsonValue $rule 'Id')
            if (-not $id) { throw "A rule in '$file' has no Id." }
            $severity = [string](Get-GPOBenchmarkJsonValue $rule 'Severity' 'Medium')
            if (-not $script:BenchmarkWeight.ContainsKey($severity)) { throw "Rule '$id': unknown Severity '$severity' (High, Medium, Low)." }
            $roles = @(Get-GPOBenchmarkJsonValue $rule 'Roles' $script:BenchmarkRole)
            foreach ($role in $roles) { if ($role -notin $script:BenchmarkRole) { throw "Rule '$id': unknown role '$role'." } }
            $match = Get-GPOBenchmarkJsonValue $rule 'Match'
            if (-not $match) { throw "Rule '$id' has no Match." }
            $expect = @(foreach ($entry in @(Get-GPOBenchmarkJsonValue $rule 'Expect' @())) { ConvertTo-GPOBenchmarkExpectation -Expect $entry -RuleId $id })
            if ($expect.Count -eq 0) { throw "Rule '$id' has no Expect entry." }
            [pscustomobject]@{
                Id = $id; Title = [string](Get-GPOBenchmarkJsonValue $rule 'Title' $id); Category = [string](Get-GPOBenchmarkJsonValue $rule 'Category' 'General')
                Roles = $roles; Severity = $severity; DomainLevelOnly = [bool](Get-GPOBenchmarkJsonValue $rule 'DomainLevelOnly' $false)
                MatchType = [string](Get-GPOBenchmarkJsonValue $match 'Type'); Key = (Get-GPOBenchmarkMatchKey -Match $match -RuleId $id)
                Expect = $expect; Remediation = [string](Get-GPOBenchmarkJsonValue $rule 'Remediation' '')
                Reference = [string](Get-GPOBenchmarkJsonValue $rule 'Reference' ''); Origin = $origin
            }
        }
    }
}

function ConvertFrom-GPOBaseline {
    <#
    .SYNOPSIS
        Turns GPO backups of a security baseline (for example the Microsoft Security Compliance Toolkit) into benchmark rules.
    .DESCRIPTION
        Every GPO backup (a folder with gpreport.xml, found recursively) is read like Compare-GPOReportFile reads it:
        report XML plus registry.pol. Each computer setting that a benchmark can test becomes a rule that expects exactly the
        value of the baseline (user rights: exactly the same members). The role follows the GPO name: "Domain Controller" applies to
        domain controllers, "Member Server" to member servers, "Domain Security" to both (account policies count only from
        the domain). All other GPOs of the baseline apply to both roles.
    .PARAMETER Path
        Folder with the baseline GPO backups.
    .PARAMETER Name
        Profile name of the baseline, for example MS-WS2022.
    .OUTPUTS
        System.Management.Automation.PSCustomObject
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Name
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Container)) { throw "The baseline path '$Path' is not a folder." }
    $reports = @(Get-ChildItem -LiteralPath $Path -Recurse -Filter 'gpreport.xml' -File)
    if ($reports.Count -eq 0) { throw "'$Path' contains no GPO backups (no gpreport.xml). Point -BaselinePath to the extracted baseline (the folder with the GPO backups)." }
    $category = @{ Registry = 'Registry policy'; Account = 'Account policy'; SysAccess = 'Security options'; Right = 'User rights'; Audit = 'Audit policy'; Service = 'System services' }
    $used = @{}
    foreach ($report in ($reports | Sort-Object FullName)) {
        $source = Resolve-GPOReportSource -Path $report.Directory.FullName
        $rows = @(Get-GPOSettingRow -XmlText $source.Xml)
        if ($source.ContentFolder) { $rows += @(Get-GPORegistryFolderRow -Folder $source.ContentFolder) }
        $roles = if ($source.Name -match 'Domain Controller') { @('DomainController') } elseif ($source.Name -match 'Member Server') { @('MemberServer') } else { $script:BenchmarkRole }
        $domainLevel = [bool]($source.Name -match 'Domain Security')
        $short = ($source.Name -replace '^MSFT\s+', '' -replace '\s+', ' ').Trim()
        foreach ($setting in @($rows | Where-Object { $_.Scope -eq 'Computer' } | ConvertTo-GPOBenchmarkSetting)) {
            # Binary blobs (certificates) are no hardening setting.
            if ($setting.Kind -eq 'Registry' -and [string]$setting.Value -match '^([0-9A-F]{2}-)+[0-9A-F]{2}( \.\.\. \(\d+ bytes\))?$') { continue }
            $id = '{0}:{1}:{2}' -f $Name, ($roles -join '+'), $setting.Key
            if ($used.ContainsKey($id)) { continue }
            $used[$id] = $true
            $expect = switch ($setting.Kind) {
                'Right' {
                    if (@($setting.Members).Count -eq 0) { @{ Operator = 'MembersEmpty' } } else { @{ Operator = 'MembersExact'; Allowed = @($setting.Members) } }
                }
                default { @{ Operator = 'Equals'; Value = $setting.Value } }
            }
            $expect.Profiles = @($Name)
            [pscustomobject]@{
                Id = $id; Title = $setting.Display; Category = $category[$setting.Kind]; Roles = $roles; Severity = 'Medium'
                DomainLevelOnly = [bool]($domainLevel -and $setting.Kind -eq 'Account'); MatchType = $setting.Kind; Key = $setting.Key
                Match = (ConvertTo-GPOBenchmarkMatch -Setting $setting)
                Expect = @(ConvertTo-GPOBenchmarkExpectation -Expect ([pscustomobject]$expect) -RuleId $id)
                Remediation = ('Set the value of the baseline GPO "{0}".' -f $short); Reference = $short; Origin = ('Baseline import: {0}' -f $Name)
            }
        }
    }
}

function ConvertTo-GPOBenchmarkMatch {
    # Original-case Match object of a normalized setting (what a catalog file needs; the inverse of Get-GPOBenchmarkMatchKey).
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param([Parameter(Mandatory)]$Setting)

    switch ($Setting.Kind) {
        'Registry' {
            $part = @(([string]$Setting.Display) -split '\\')
            if ($part.Count -lt 3) { throw "The registry path '$($Setting.Display)' has no hive, key and value name." }
            [ordered]@{ Type = 'Registry'; Hive = $part[0].ToUpperInvariant(); Key = ($part[1..($part.Count - 2)] -join '\'); ValueName = $part[$part.Count - 1] }
        }
        'Audit' { [ordered]@{ Type = 'Audit'; Guid = ([string]$Setting.Key).Substring('audit:'.Length).Trim('{', '}').ToUpperInvariant() } }
        default { [ordered]@{ Type = [string]$Setting.Kind; Name = [string]$Setting.Display } }
    }
}

function ConvertTo-GPOBenchmarkCatalogDocument {
    # JSON text of a catalog file (the format that -CatalogPath reads) for rules that carry a Match object.
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][string]$Description,
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Rule
    )

    $ruleItem = foreach ($entry in $Rule) {
        $item = [ordered]@{ Id = $entry.Id; Title = $entry.Title; Category = $entry.Category; Severity = $entry.Severity }
        if (@($entry.Roles).Count -lt $script:BenchmarkRole.Count) { $item.Roles = @($entry.Roles) }
        if ($entry.DomainLevelOnly) { $item.DomainLevelOnly = $true }
        $item.Match = $entry.Match
        $item.Expect = @(foreach ($expect in $entry.Expect) {
                $line = [ordered]@{ Profiles = @($expect.Profiles); Operator = $expect.Operator }
                if ($null -ne $expect.Value) { $line.Value = $expect.Value }
                if (@($expect.Values).Count -gt 0) { $line.Values = @($expect.Values) }
                foreach ($bound in 'Min', 'Max') { if ($null -ne $expect.$bound) { $line[$bound] = $expect.$bound } }
                foreach ($flag in 'AllowZero', 'NotZero') { if ($expect.$flag) { $line[$flag] = $true } }
                foreach ($list in 'Allowed', 'Required', 'Forbidden') { if (@($expect.$list).Count -gt 0) { $line[$list] = @($expect.$list) } }
                if ($expect.Reference) { $line.Reference = $expect.Reference }
                $line
            })
        if ($entry.Remediation) { $item.Remediation = $entry.Remediation }
        if ($entry.Reference) { $item.Reference = $entry.Reference }
        $item
    }
    $document = [ordered]@{
        Name = $Name; Description = $Description; Version = '1'; Generated = (Get-Date -Format 'yyyy-MM-dd'); Rules = @($ruleItem)
    }
    $document | ConvertTo-Json -Depth 8
}

# Audit subcategory (blanks removed, lower case) -> GUID, with the names the DISA STIGs use ("Logon/Logoff >> Logon - Success").
$script:StigAuditSubcategory = @{}
foreach ($entry in @(
        'Credential Validation=923F', 'Kerberos Authentication Service=9242', 'Kerberos Service Ticket Operations=9240', 'Other Account Logon Events=9241'
        'Application Group Management=9239', 'Computer Account Management=9236', 'Distribution Group Management=9238'
        'Other Account Management Events=923A', 'Security Group Management=9237', 'User Account Management=9235'
        'DPAPI Activity=922D', 'Plug and Play Events=9248', 'Process Creation=922B', 'Process Termination=922C', 'RPC Events=922E', 'Token Right Adjusted Events=924A'
        'Detailed Directory Service Replication=923E', 'Directory Service Access=923B', 'Directory Service Changes=923C', 'Directory Service Replication=923D'
        'Account Lockout=9217', 'User / Device Claims=9247', 'Group Membership=9249', 'IPsec Extended Mode=921A', 'IPsec Main Mode=9218', 'IPsec Quick Mode=9219'
        'Logoff=9216', 'Logon=9215', 'Network Policy Server=9243', 'Other Logon/Logoff Events=921C', 'Special Logon=921B'
        'Application Generated=9222', 'Central Policy Staging=9246', 'Certification Services=9221', 'Detailed File Share=9244', 'File Share=9224', 'File System=921D'
        'Filtering Platform Connection=9226', 'Filtering Platform Packet Drop=9225', 'Handle Manipulation=9223', 'Kernel Object=921F'
        'Other Object Access Events=9227', 'Registry=921E', 'Removable Storage=9245', 'SAM=9220'
        'Audit Policy Change=922F', 'Authentication Policy Change=9230', 'Authorization Policy Change=9231', 'Filtering Platform Policy Change=9233'
        'MPSSVC Rule-Level Policy Change=9232', 'Other Policy Change Events=9234'
        'Non Sensitive Privilege Use=9229', 'Other Privilege Use Events=922A', 'Sensitive Privilege Use=9228'
        'IPsec Driver=9213', 'Other System Events=9214', 'Security State Change=9210', 'Security System Extension=9211', 'System Integrity=9212'
    )) {
    $subcategory, $suffix = $entry -split '='
    $script:StigAuditSubcategory[($subcategory -replace '\s', '').ToLowerInvariant()] = '0CCE{0}-69AE-11D9-BED3-505054503030' -f $suffix
}

# User right as the Local Security Policy names it (lower case) -> constant of the policy.
$script:StigUserRight = @{}
foreach ($entry in @(
        'Access Credential Manager as a trusted caller=SeTrustedCredManAccessPrivilege', 'Access this computer from the network=SeNetworkLogonRight'
        'Act as part of the operating system=SeTcbPrivilege', 'Add workstations to domain=SeMachineAccountPrivilege'
        'Adjust memory quotas for a process=SeIncreaseQuotaPrivilege', 'Allow log on locally=SeInteractiveLogonRight'
        'Allow log on through Remote Desktop Services=SeRemoteInteractiveLogonRight', 'Back up files and directories=SeBackupPrivilege'
        'Bypass traverse checking=SeChangeNotifyPrivilege', 'Change the system time=SeSystemtimePrivilege', 'Change the time zone=SeTimeZonePrivilege'
        'Create a pagefile=SeCreatePagefilePrivilege', 'Create a token object=SeCreateTokenPrivilege', 'Create global objects=SeCreateGlobalPrivilege'
        'Create permanent shared objects=SeCreatePermanentPrivilege', 'Create symbolic links=SeCreateSymbolicLinkPrivilege', 'Debug programs=SeDebugPrivilege'
        'Deny access to this computer from the network=SeDenyNetworkLogonRight', 'Deny log on as a batch job=SeDenyBatchLogonRight'
        'Deny log on as a service=SeDenyServiceLogonRight', 'Deny log on locally=SeDenyInteractiveLogonRight'
        'Deny log on through Remote Desktop Services=SeDenyRemoteInteractiveLogonRight'
        'Enable computer and user accounts to be trusted for delegation=SeEnableDelegationPrivilege'
        'Force shutdown from a remote system=SeRemoteShutdownPrivilege', 'Generate security audits=SeAuditPrivilege'
        'Impersonate a client after authentication=SeImpersonatePrivilege', 'Increase scheduling priority=SeIncreaseBasePriorityPrivilege'
        'Load and unload device drivers=SeLoadDriverPrivilege', 'Lock pages in memory=SeLockMemoryPrivilege', 'Log on as a batch job=SeBatchLogonRight'
        'Log on as a service=SeServiceLogonRight', 'Manage auditing and security log=SeSecurityPrivilege'
        'Modify firmware environment values=SeSystemEnvironmentPrivilege', 'Perform volume maintenance tasks=SeManageVolumePrivilege'
        'Profile single process=SeProfileSingleProcessPrivilege', 'Profile system performance=SeSystemProfilePrivilege'
        'Replace a process level token=SeAssignPrimaryTokenPrivilege', 'Restore files and directories=SeRestorePrivilege'
        'Shut down the system=SeShutdownPrivilege', 'Synchronize directory service data=SeSyncAgentPrivilege'
        'Take ownership of files or other objects=SeTakeOwnershipPrivilege'
        'Obtain an impersonation token for another user in the same session=SeDelegateSessionUserImpersonatePrivilege'
        'Increase a process working set=SeIncreaseWorkingSetPrivilege', 'Modify an object label=SeRelabelPrivilege'
        'Remove computer from docking station=SeUndockPrivilege'
    )) {
    $right, $constant = $entry -split '='
    $script:StigUserRight[$right.ToLowerInvariant()] = $constant
}

# Group names of STIG lists -> SID (domain groups as *-RID patterns that match in any domain).
$script:StigGroupSid = @{}
foreach ($rid in $script:DomainRidName.Keys) { $script:StigGroupSid[([string]$script:DomainRidName[$rid]).ToLowerInvariant()] = '*-{0}' -f $rid }
foreach ($sid in $script:WellKnownSid.Keys) { $script:StigGroupSid[([string]$script:WellKnownSid[$sid]).ToLowerInvariant()] = $sid }

# Account policies a STIG states as "less than N" / "greater than N". Fixed = the policy must have exactly that value.
$script:StigAccountRule = @(
    @{ Text = 'Enforce password history'; Name = 'PasswordHistorySize'; Operator = 'AtLeast' }
    @{ Text = 'Maximum password age'; Name = 'MaximumPasswordAge'; Operator = 'AtMost'; NotZero = $true }
    @{ Text = 'Minimum password age'; Name = 'MinimumPasswordAge'; Operator = 'AtLeast'; Default = 1 }
    @{ Text = 'Minimum password length'; Name = 'MinimumPasswordLength'; Operator = 'AtLeast' }
    @{ Text = 'Password must meet complexity requirements'; Name = 'PasswordComplexity'; Operator = 'Equals'; Fixed = 1 }
    @{ Text = 'Store passwords using reversible encryption'; Name = 'ClearTextPassword'; Operator = 'Equals'; Fixed = 0 }
    @{ Text = 'Account lockout duration'; Name = 'LockoutDuration'; Operator = 'AtLeast'; AllowZero = $true }
    @{ Text = 'Account lockout threshold'; Name = 'LockoutBadCount'; Operator = 'Between' }
    @{ Text = 'Reset account lockout counter after'; Name = 'ResetLockoutCount'; Operator = 'AtLeast' }
    @{ Text = 'Enforce user logon restrictions'; Name = 'TicketValidateClient'; Operator = 'Equals'; Fixed = 1 }
    @{ Text = 'Maximum lifetime for service ticket'; Name = 'MaxServiceAge'; Operator = 'AtMost'; NotZero = $true }
    @{ Text = 'Maximum lifetime for user ticket renewal'; Name = 'MaxRenewAge'; Operator = 'AtMost'; NotZero = $true }
    @{ Text = 'Maximum lifetime for user ticket'; Name = 'MaxTicketAge'; Operator = 'AtMost'; NotZero = $true }
    @{ Text = 'Maximum tolerance for computer clock synchronization'; Name = 'MaxClockSkew'; Operator = 'AtMost'; NotZero = $true }
)

function ConvertTo-GPOStigSid {
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Name)

    $text = ($Name -replace '\(.*?\)', '' -replace '^.*\\', '' -replace '\s+', ' ').Trim().TrimEnd('.', ',', ';').ToLowerInvariant()
    foreach ($candidate in @($text, ($text -replace '\s+groups?$', ''))) {
        if ($script:StigGroupSid.ContainsKey($candidate)) { return $script:StigGroupSid[$candidate] }
    }
    $null
}

function Get-GPOStigRegistryBlock {
    # The "Registry Hive / Registry Path / Value Name / Value Type / Value" blocks of a STIG check text.
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([AllowEmptyString()][string]$Text)

    $label = [ordered]@{
        Path = '^\s*Registry\s+(?:Path|Key)\s*:?\s*(.*)$'; Name = '^\s*Value\s+Name\s*:?\s*(.*)$'
        Type = '^\s*(?:Value\s+)?Type\s*:?\s*(REG_.*)$'; Value = '^\s*Value(?!\s*(?:Name|Type)\b)\s*:?\s*(.*)$'
    }
    $block = $null
    $current = ''
    foreach ($line in ($Text -split '\r?\n')) {
        $hive = [regex]::Match($line, '^\s*Registry\s+Hive\s*:\s*(.*)$', 'IgnoreCase')
        if ($hive.Success) {
            if ($block) { $block }
            $block = [pscustomobject]@{ Hive = $hive.Groups[1].Value.Trim(); Path = ''; Name = ''; Type = ''; Value = '' }
            $current = ''
            continue
        }
        if (-not $block) { continue }
        if ([string]::IsNullOrWhiteSpace($line)) { $current = ''; continue }
        $matched = $false
        foreach ($field in $label.Keys) {
            $hit = [regex]::Match($line, $label[$field], 'IgnoreCase')
            if ($hit.Success) {
                if (-not $block.$field) { $block.$field = $hit.Groups[1].Value.Trim() }
                $current = $field
                $matched = $true
                break
            }
        }
        if (-not $matched -and $current -eq 'Value' -and $line -match '^\s*(?:\(|or\b)') { $block.Value = ($block.Value + ' ' + $line.Trim()).Trim() }
    }
    if ($block) { $block }
}

function ConvertFrom-GPOStigRegistryValue {
    # "Value: 0x00000001 (1)", "... or less (excluding 0)", "0x00000001 (1) or 0x00000002 (2)" -> expectation, or a reason why not.
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([AllowEmptyString()][string]$Type, [AllowEmptyString()][string]$Text)

    $kind = [regex]::Match($Type, 'REG_[A-Z_]+', 'IgnoreCase').Value.ToUpperInvariant()
    $value = ($Text -replace '\s+', ' ').Trim()
    if ($kind -in 'REG_SZ', 'REG_EXPAND_SZ') {
        $clean = $value.Trim('"', ' ')
        # "1 (Lock Workstation) or 2 (Force Logoff)" -> one of the leading tokens
        $option = @($clean -split '\s+or\s+' | ForEach-Object { ($_ -replace '\(.*?\)', '').Trim().Trim('"') })
        if ($option.Count -gt 1 -and @($option | Where-Object { $_ -notmatch '^\S+$' }).Count -eq 0) {
            return [pscustomobject]@{ Expect = [ordered]@{ Operator = 'OneOf'; Values = @($option) }; Reason = '' }
        }
        if ($clean -eq '' -or $clean -match '\s(?:or|and)\s' -or @($clean -split ' ').Count -gt 1) { return [pscustomobject]@{ Expect = $null; Reason = 'text value that is not machine readable' } }
        return [pscustomobject]@{ Expect = [ordered]@{ Operator = 'Equals'; Value = $clean }; Reason = '' }
    }
    if ($kind -and $kind -notin 'REG_DWORD', 'REG_QWORD') { return [pscustomobject]@{ Expect = $null; Reason = "registry type $kind is not supported" } }

    $number = [System.Collections.Generic.List[long]]::new()
    foreach ($hit in [regex]::Matches($value, '0x(?<hex>[0-9a-fA-F]{1,16})(?:\s*\((?<dec>\d+)\))?|(?<![\w.])(?<bare>\d+)(?![\w.])')) {
        if ($hit.Groups['hex'].Success) { $number.Add([Convert]::ToInt64($hit.Groups['hex'].Value, 16)) } else { $number.Add([long]$hit.Groups['bare'].Value) }
    }
    if ($number.Count -eq 0) { return [pscustomobject]@{ Expect = $null; Reason = 'no numeric value' } }
    $expect = if ($value -match '(?i)\bor\s+(?:greater|higher|more)\b') {
        [ordered]@{ Operator = 'AtLeast'; Value = $number[0] }
    } elseif ($value -match '(?i)\bor\s+(?:less|lower|fewer)\b') {
        $limit = [ordered]@{ Operator = 'AtMost'; Value = $number[0] }
        if ($value -match '(?i)excluding\s+"?(?:0|zero)\b|\bnot\s+"?(?:0|zero)\b') { $limit.NotZero = $true }
        $limit
    } elseif ($number.Count -gt 1) {
        [ordered]@{ Operator = 'OneOf'; Values = @($number | Select-Object -Unique) }
    } else {
        [ordered]@{ Operator = 'Equals'; Value = $number[0] }
    }
    [pscustomobject]@{ Expect = $expect; Reason = '' }
}

function Get-GPOStigRole {
    # A STIG has separate rules for domain controllers and member servers; the title (then the check text) says which one a rule is for.
    [CmdletBinding()]
    [OutputType([string[]])]
    param([AllowEmptyString()][string]$Title, [AllowEmptyString()][string]$Text)

    $dc = $Title -match '(?i)domain controller'
    $member = $Title -match '(?i)member server|standalone|non-?domain'
    if ($dc -and -not $member) { return @('DomainController') }
    if ($member -and -not $dc) { return @('MemberServer') }
    if (-not $dc -and -not $member) {
        if ($Text -match '(?i)applies to (?:domain-joined )?member servers|domain controllers?[^.]{0,40}\b(?:NA|not applicable)\b|does not apply to domain controllers') { return @('MemberServer') }
        if ($Text -match '(?i)applies to domain controllers|member servers?[^.]{0,40}\b(?:NA|not applicable)\b|does not apply to member servers') { return @('DomainController') }
    }
    $script:BenchmarkRole
}

function ConvertFrom-GPOStigCheck {
    # Turns the check text of a STIG rule into checks (registry value, audit subcategory, user right, account policy) or says why it cannot.
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([AllowEmptyString()][string]$Text)

    $item = [System.Collections.Generic.List[object]]::new()
    $reason = ''
    $blank = [pscustomobject]@{ Item = @(); Reason = 'No machine readable check (manual review needed)' }

    # Registry values
    $block = @(Get-GPOStigRegistryBlock -Text $Text)
    foreach ($entry in $block) {
        if ($entry.Hive -notmatch '(?i)LOCAL_MACHINE|^HKLM') { $reason = 'registry value of the user or another hive (only HKLM is tested)'; continue }
        $path = ([string]$entry.Path).Trim().Trim('\')
        $valueName = ([string]$entry.Name -replace '\s+\(.*$', '').Trim().Trim('"')
        if (-not $path -or -not $valueName) { $reason = 'registry path or value name missing'; continue }
        $value = ConvertFrom-GPOStigRegistryValue -Type $entry.Type -Text $entry.Value
        if (-not $value.Expect) { $reason = $value.Reason; continue }
        $item.Add([pscustomobject]@{
                Category = 'Registry policy'; DomainLevelOnly = $false; Expect = $value.Expect
                Match = [ordered]@{ Type = 'Registry'; Hive = 'HKLM'; Key = $path; ValueName = $valueName }
            })
    }
    if ($block.Count -gt 0) {
        if ($item.Count -gt 0) { return [pscustomobject]@{ Item = $item.ToArray(); Reason = '' } }
        return [pscustomobject]@{ Item = @(); Reason = $reason }
    }

    # Advanced audit policy: "Logon/Logoff >> Logon - Success"
    $audit = [regex]::Matches($Text, '(?m)^\s*(?:Account Logon|Account Management|Detailed Tracking|DS Access|Logon/Logoff|Object Access|Policy Change|Privilege Use|System)\s*>>\s*(?<sub>.+?)\s+-\s+(?<flag>Success and Failure|Success|Failure)\s*$')
    foreach ($hit in $audit) {
        $guid = $script:StigAuditSubcategory[($hit.Groups['sub'].Value -replace '\s', '').ToLowerInvariant()]
        if (-not $guid) { $guid = $script:StigAuditSubcategory[($hit.Groups['sub'].Value -replace '^\s*Audit\s+(?=Audit\b)', '' -replace '\s', '').ToLowerInvariant()] }
        if (-not $guid) { $reason = "unknown audit subcategory '$($hit.Groups['sub'].Value.Trim())'"; continue }
        $flag = if ($hit.Groups['flag'].Value -eq 'Success and Failure') { 'SuccessAndFailure' } else { $hit.Groups['flag'].Value }
        $item.Add([pscustomobject]@{
                Category = 'Audit policy'; DomainLevelOnly = $false; Expect = [ordered]@{ Operator = 'AuditFlags'; Value = $flag }
                Match = [ordered]@{ Type = 'Audit'; Guid = $guid }
            })
    }
    if ($audit.Count -gt 0) { return [pscustomobject]@{ Item = $item.ToArray(); Reason = $reason } }

    # User rights: "If any accounts or groups other than the following are granted the "X" user right, this is a finding: - A - B"
    $right = [regex]::Match($Text, '(?is)If any[^"]{0,160}?(?:granted|defined for|assigned) (?:to )?the "(?<r>[^"]+)" user right')
    if ($right.Success) {
        $rightName = ($right.Groups['r'].Value -replace '\s+', ' ').Trim()
        $constant = if ($rightName -match '^Se[A-Za-z]+(?:Privilege|Right)$') { $rightName } else { $script:StigUserRight[$rightName.ToLowerInvariant()] }
        if (-not $constant) { return [pscustomobject]@{ Item = @(); Reason = "unknown user right '$($right.Groups['r'].Value)'" } }
        $expect = $null
        if ($right.Value -notmatch '(?i)other than the following') {
            $expect = [ordered]@{ Operator = 'MembersEmpty' }
        } else {
            $name = [System.Collections.Generic.List[string]]::new()
            $started = $false
            foreach ($line in (($Text.Substring($right.Index + $right.Length) -split '\r?\n') | Select-Object -Skip 1)) {
                if ([string]::IsNullOrWhiteSpace($line)) { if ($started) { break } else { continue } }
                $bullet = [regex]::Match($line, '^\s*[-*\u2022]\s*(.+?)\s*$')
                if (-not $bullet.Success) { if ($started) { break } else { return [pscustomobject]@{ Item = @(); Reason = 'list of accounts has an unknown format' } } }
                $started = $true
                $name.Add($bullet.Groups[1].Value)
            }
            if ($name.Count -eq 0) { return [pscustomobject]@{ Item = @(); Reason = 'no list of accounts found' } }
            $sid = [System.Collections.Generic.List[string]]::new()
            foreach ($member in $name) {
                $found = ConvertTo-GPOStigSid -Name $member
                if (-not $found) { return [pscustomobject]@{ Item = @(); Reason = "no SID known for '$member'" } }
                $sid.Add($found)
            }
            $expect = [ordered]@{ Operator = 'MembersOnly'; Allowed = @($sid | Select-Object -Unique) }
        }
        $item.Add([pscustomobject]@{ Category = 'User rights'; DomainLevelOnly = $false; Expect = $expect; Match = [ordered]@{ Type = 'Right'; Name = $constant } })
        return [pscustomobject]@{ Item = $item.ToArray(); Reason = '' }
    }

    # Account policy
    if ($Text -match '(?i)Account Policies') {
        foreach ($account in $script:StigAccountRule) {
            if ($Text -notmatch ('(?i)"?' + [regex]::Escape($account.Text) + '"?')) { continue }
            $limit = [regex]::Match($Text, '(?i)\b(?:less|fewer|greater|more)\s+than\s+"?(?<n>\d+)"?')
            $expect = [ordered]@{ Operator = $account.Operator }
            if ($account.ContainsKey('Fixed')) {
                $expect.Value = $account.Fixed
            } else {
                $number = if ($limit.Success) { [long]$limit.Groups['n'].Value } elseif ($account.ContainsKey('Default')) { [long]$account.Default } else { $null }
                if ($null -eq $number) { return [pscustomobject]@{ Item = @(); Reason = 'no limit found in the check text' } }
                if ($account.Operator -eq 'Between') { $expect.Min = 1; $expect.Max = $number } else { $expect.Value = $number }
                if ($account.ContainsKey('NotZero')) { $expect.NotZero = $true }
                if ($account.ContainsKey('AllowZero')) { $expect.AllowZero = $true }
            }
            $item.Add([pscustomobject]@{ Category = 'Account policy'; DomainLevelOnly = $true; Expect = $expect; Match = [ordered]@{ Type = 'Account'; Name = $account.Name } })
            return [pscustomobject]@{ Item = $item.ToArray(); Reason = '' }
        }
    }
    $blank
}

function Expand-GPOStigZip {
    # Extracts the XML and ZIP entries of a ZIP (the files of a STIG download); entries that would leave the target folder are skipped.
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$ZipPath, [Parameter(Mandatory)][string]$Destination)

    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $null = New-Item -ItemType Directory -Path $Destination -Force
    $root = [System.IO.Path]::GetFullPath($Destination).TrimEnd('\', '/') + [System.IO.Path]::DirectorySeparatorChar
    $zip = [System.IO.Compression.ZipFile]::OpenRead($ZipPath)
    try {
        foreach ($entry in $zip.Entries) {
            if ($entry.Name -notmatch '(?i)\.(xml|zip)$') { continue }
            $target = [System.IO.Path]::GetFullPath((Join-Path $Destination $entry.FullName))
            if (-not $target.StartsWith($root, [System.StringComparison]::OrdinalIgnoreCase)) { continue }
            $null = New-Item -ItemType Directory -Path (Split-Path -Path $target -Parent) -Force
            [System.IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $target, $true)
        }
    } finally { $zip.Dispose() }
}

function Resolve-GPOStigSource {
    # The XCCDF file of a STIG from an XML file, a folder or the ZIP that DISA publishes (also a ZIP inside it).
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][string]$Path)

    if (-not (Test-Path -LiteralPath $Path)) { throw "The STIG path '$Path' does not exist." }
    $item = Get-Item -LiteralPath $Path
    $temp = $null
    $file = @()
    try {
        if (-not $item.PSIsContainer -and $item.Extension -ne '.zip') {
            $file = @($item)
        } else {
            $search = $item.FullName
            if (-not $item.PSIsContainer) {
                $temp = Join-Path ([System.IO.Path]::GetTempPath()) ('gpostig-' + [guid]::NewGuid().ToString('N'))
                Expand-GPOStigZip -ZipPath $item.FullName -Destination $temp
                $search = $temp
            }
            $file = @(Get-ChildItem -LiteralPath $search -Recurse -Filter '*.xml' -File | Where-Object { $_.Name -match '(?i)xccdf' })
            if ($file.Count -eq 0) {
                foreach ($inner in @(Get-ChildItem -LiteralPath $search -Recurse -Filter '*.zip' -File)) {
                    if (-not $temp) { $temp = Join-Path ([System.IO.Path]::GetTempPath()) ('gpostig-' + [guid]::NewGuid().ToString('N')) }
                    Expand-GPOStigZip -ZipPath $inner.FullName -Destination (Join-Path $temp ([System.IO.Path]::GetFileNameWithoutExtension($inner.Name)))
                }
                if ($temp) { $file = @(Get-ChildItem -LiteralPath $temp -Recurse -Filter '*.xml' -File | Where-Object { $_.Name -match '(?i)xccdf' }) }
            }
            $manual = @($file | Where-Object { $_.Name -match '(?i)manual' })
            if ($manual.Count -gt 0) { $file = $manual }
        }
        if ($file.Count -eq 0) { throw "'$Path' contains no STIG (no *-xccdf.xml). Download the STIG ZIP from public.cyber.mil/stigs/downloads and point -StigPath to it." }
        if ($file.Count -gt 1) { throw "'$Path' contains $($file.Count) STIGs ($(($file | ForEach-Object { $_.Name }) -join ', ')). Point -StigPath to one XCCDF file." }
        $settings = [System.Xml.XmlReaderSettings]::new()
        $settings.DtdProcessing = [System.Xml.DtdProcessing]::Prohibit
        $settings.XmlResolver = $null
        $reader = [System.Xml.XmlReader]::Create($file[0].FullName, $settings)
        try {
            $document = [System.Xml.XmlDocument]::new()
            $document.XmlResolver = $null
            $document.Load($reader)
        } finally { $reader.Dispose() }
    } finally {
        if ($temp -and (Test-Path -LiteralPath $temp)) { Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue }
    }
    [pscustomobject]@{ Document = $document; File = $file[0].Name }
}

function ConvertFrom-GPOStig {
    <#
    .SYNOPSIS
        Turns a DISA STIG (XCCDF) into benchmark rules and a list of the rules that could not be converted.
    .DESCRIPTION
        Reads the rules of the STIG and converts what a Group Policy benchmark can test: registry values of the computer, advanced audit
        policy, user rights and account policy. Everything else (file permissions, installed features, manual checks) is returned in
        Skipped with the reason. Severity CAT I, II and III become High, Medium and Low. The role follows the rule title
        (domain controllers, member servers); a rule that names none applies to both.
    .PARAMETER Path
        XCCDF file, folder or the STIG ZIP of public.cyber.mil.
    .PARAMETER Name
        Profile name of the rules, for example STIG-WS2025.
    .OUTPUTS
        System.Management.Automation.PSCustomObject with Rule, Skipped, Title and Release
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Name
    )

    $source = Resolve-GPOStigSource -Path $Path
    $document = $source.Document
    $child = {
        param($node, $local)
        $found = $node.SelectSingleNode("*[local-name()='$local']")
        if ($found) { [string]$found.InnerText } else { '' }
    }
    $title = ((& $child $document.DocumentElement 'title') -replace '\s+', ' ').Trim()
    $releaseNode = $document.SelectSingleNode("//*[local-name()='plain-text' and @id='release-info']")
    $release = if ($releaseNode) { ([string]$releaseNode.InnerText -replace '\s+', ' ').Trim() } else { $source.File }
    $rule = [System.Collections.Generic.List[object]]::new()
    $skipped = [System.Collections.Generic.List[object]]::new()
    $used = @{}
    foreach ($node in $document.SelectNodes("//*[local-name()='Rule']")) {
        $vulnId = if ($node.ParentNode -and $node.ParentNode.LocalName -eq 'Group') { [string]$node.ParentNode.GetAttribute('id') } else { '' }
        $ruleId = [string]$node.GetAttribute('id')
        $stigId = (& $child $node 'version').Trim()
        if (-not $stigId) { $stigId = if ($vulnId) { $vulnId } else { $ruleId } }
        $ruleTitle = ((& $child $node 'title') -replace '\s+', ' ').Trim()
        $severity = switch ([string]$node.GetAttribute('severity')) { 'high' { 'High' } 'low' { 'Low' } default { 'Medium' } }
        $check = $node.SelectSingleNode("*[local-name()='check']/*[local-name()='check-content']")
        $checkText = if ($check) { [string]$check.InnerText } else { '' }
        $converted = ConvertFrom-GPOStigCheck -Text $checkText
        if (@($converted.Item).Count -eq 0) {
            $skipped.Add([pscustomobject]@{ StigId = $stigId; VulnId = $vulnId; Severity = $severity; Title = $ruleTitle; Reason = $converted.Reason })
            continue
        }
        $fix = ((& $child $node 'fixtext') -replace '\s+', ' ').Trim()
        if ($fix.Length -gt 600) { $fix = $fix.Substring(0, 597) + '...' }
        $role = @(Get-GPOStigRole -Title $ruleTitle -Text $checkText)
        $reference = (@($vulnId, $ruleId) | Where-Object { $_ }) -join ' / '
        $index = 0
        foreach ($entry in @($converted.Item)) {
            $index++
            $id = if (@($converted.Item).Count -gt 1) { '{0}-{1}' -f $stigId, $index } else { $stigId }
            if ($used.ContainsKey($id)) { $id = '{0}-{1}' -f $id, $ruleId }
            $used[$id] = $true
            $expect = [pscustomobject]$entry.Expect
            $expect | Add-Member -NotePropertyName Profiles -NotePropertyValue @($Name)
            $match = $entry.Match
            $rule.Add([pscustomobject]@{
                    Id = $id; Title = $ruleTitle; Category = $entry.Category; Roles = $role; Severity = $severity
                    DomainLevelOnly = [bool]$entry.DomainLevelOnly; MatchType = [string]$match.Type; Key = (Get-GPOBenchmarkMatchKey -Match ([pscustomobject]$match) -RuleId $id)
                    Match = $match; Expect = @(ConvertTo-GPOBenchmarkExpectation -Expect $expect -RuleId $id)
                    Remediation = $fix; Reference = $reference; Origin = ('STIG import: {0}' -f $Name)
                })
        }
    }
    [pscustomobject]@{ Rule = $rule.ToArray(); Skipped = $skipped.ToArray(); Title = $title; Release = $release }
}

function Get-GPOBenchmarkRunInput {
    # Everything an offline benchmark or catalog conversion needs from a run folder: GPOs with filters, effective order, link targets and settings by GPO id.
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][string]$Path)

    $run = Import-GPORun -Path $Path
    $effectiveFile = Join-Path $run.Path 'EffectivePolicy.csv'
    if (-not (Test-Path -LiteralPath $effectiveFile)) { throw "'$($run.Path)' has no EffectivePolicy.csv." }
    $effective = @(Import-Csv -LiteralPath $effectiveFile -Delimiter ';' -Encoding UTF8)
    $permissions = @{}
    $permissionFile = Join-Path $run.Path 'Permissions.csv'
    if (Test-Path -LiteralPath $permissionFile) {
        foreach ($row in (Import-Csv -LiteralPath $permissionFile -Delimiter ';' -Encoding UTF8)) {
            $key = $row.GpoId.ToLowerInvariant()
            if (-not $permissions.ContainsKey($key)) { $permissions[$key] = [System.Collections.Generic.List[object]]::new() }
            $permissions[$key].Add([pscustomobject]@{ Sid = $row.Sid; Name = $row.Name; Permission = $row.Permission; Denied = ($row.Denied -eq 'True') })
        }
    }
    $inventory = @(foreach ($gpo in $run.Inventory) {
            $key = $gpo.Id.ToLowerInvariant()
            $copy = [ordered]@{}
            foreach ($property in $gpo.PSObject.Properties) { $copy[$property.Name] = $property.Value }
            if ($permissions.ContainsKey($key)) { $copy['Permissions'] = $permissions[$key].ToArray() }
            if ($gpo.PSObject.Properties['SecurityFiltering']) { $copy['SecurityFiltering'] = @($gpo.SecurityFiltering) }
            [pscustomobject]$copy
        })
    $linkTarget = @($run.LinkTargets | Where-Object { $_ })
    if ($linkTarget.Count -eq 0 -or -not $linkTarget[0].PSObject.Properties['Scope']) {
        throw "The run '$($run.Path)' was created by an older module version (LinkTargets.csv is missing or has no Scope column). Create a new documentation run and evaluate that."
    }
    $targetDn = @($linkTarget | Where-Object { $_.Scope -ne 'Site' } | ForEach-Object { $_.DistinguishedName })
    $domainDn = @($linkTarget | Where-Object { $_.Scope -eq 'Domain' } | ForEach-Object { $_.DistinguishedName } | Select-Object -First 1)
    if (-not $domainDn) { $domainDn = @($targetDn | Sort-Object Length | Select-Object -First 1) }
    $settingsById = @{}
    foreach ($row in $run.Settings) {
        $key = ([string]$row.GpoId).ToLowerInvariant()
        if (-not $settingsById.ContainsKey($key)) { $settingsById[$key] = [System.Collections.Generic.List[object]]::new() }
        $settingsById[$key].Add($row)
    }
    [pscustomobject]@{ Run = $run; Effective = $effective; Inventory = $inventory; TargetDn = $targetDn; DomainDn = [string]$domainDn[0]; SettingsById = $settingsById }
}

function ConvertFrom-GPOEffectivePolicy {
    <#
    .SYNOPSIS
        Turns the effective computer policy of an OU in a documentation run into benchmark rules (a customer baseline).
    .DESCRIPTION
        Resolves the GPOs that apply to the OU in precedence order (links, Enforced, Block Inheritance, disabled computer
        configuration; filtered GPOs count as conditional) and takes the winning value of every testable computer setting.
        Each of them becomes a rule that expects exactly that value (user rights: exactly those members). The GPO that wins
        is the reference of the rule, the GPOs it overrides are named there, so an override of a Microsoft baseline by the
        customer's own GPO is visible. For a domain controller the account policy counts only from GPOs linked at the domain.
    .PARAMETER Path
        Run folder of New-GPODocumentation.
    .PARAMETER Name
        Profile name of the rules.
    .PARAMETER TargetOu
        Distinguished name of the OU (default: the Domain Controllers OU of the run).
    .PARAMETER Role
        DomainController or MemberServer (default: DomainController for the Domain Controllers OU, otherwise MemberServer).
    .PARAMETER ExcludeConditional
        Leave out settings that only come from a conditional GPO (security filtering or WMI filter).
    .OUTPUTS
        System.Management.Automation.PSCustomObject with Rule, Description, Conditional, Excluded and Overridden
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Name,
        [string]$TargetOu,
        [ValidateSet('DomainController', 'MemberServer')][string]$Role,
        [switch]$ExcludeConditional
    )

    $runInput = Get-GPOBenchmarkRunInput -Path $Path
    $ou = $TargetOu
    if (-not $ou) {
        $ou = [string](@($runInput.TargetDn | Where-Object { $_ -match '^OU=Domain Controllers,' } | Select-Object -First 1)[0])
        if (-not $ou) { throw 'No OU to convert: specify -TargetOu (the Domain Controllers OU was not found in the run).' }
    }
    $known = @($runInput.TargetDn | Where-Object { $_ -eq $ou })
    if ($known.Count -eq 0) { throw "The OU '$ou' is not a link target of the run. Link targets: $((@($runInput.TargetDn) | Select-Object -First 12) -join '; ')" }
    $ou = [string]$known[0]
    $ouRole = if ($Role) { $Role } elseif ($ou -match '^OU=Domain Controllers,') { 'DomainController' } else { 'MemberServer' }

    $policy = @(Get-GPOOuPolicy -TargetDn $ou -EffectiveOrder $runInput.Effective -Inventory $runInput.Inventory -Role $ouRole)
    $all = Get-GPOBenchmarkEffectiveSetting -Policy $policy -SettingsByGpoId $runInput.SettingsById
    $domainOnly = if ($ouRole -eq 'DomainController' -and $runInput.DomainDn) {
        Get-GPOBenchmarkEffectiveSetting -Policy $policy -SettingsByGpoId $runInput.SettingsById -OnlyLinkedAt $runInput.DomainDn
    } else { $all }
    $category = @{ Registry = 'Registry policy'; Account = 'Account policy'; SysAccess = 'Security options'; Right = 'User rights'; Audit = 'Audit policy'; Service = 'System services' }
    $rule = [System.Collections.Generic.List[object]]::new()
    $conditional = 0
    $excluded = 0
    $overriddenCount = 0
    foreach ($key in @($all.Keys | Sort-Object)) {
        $setting = $all[$key]
        $domainLevel = [bool]($setting.Kind -eq 'Account' -and $ouRole -eq 'DomainController')
        if ($domainLevel) {
            if (-not $domainOnly.ContainsKey($key)) { continue }
            $setting = $domainOnly[$key]
        }
        # Binary blobs (certificates) are no hardening setting.
        if ($setting.Kind -eq 'Registry' -and [string]$setting.Value -match '^([0-9A-F]{2}-)+[0-9A-F]{2}( \.\.\. \(\d+ bytes\))?$') { continue }
        if ($setting.Conditional) {
            if ($ExcludeConditional) { $excluded++; continue }
            $conditional++
        }
        $expect = switch ($setting.Kind) {
            'Right' {
                if (@($setting.Members).Count -eq 0) { @{ Operator = 'MembersEmpty' } } else { @{ Operator = 'MembersExact'; Allowed = @($setting.Members | ForEach-Object { ConvertTo-GPOPortableSid -Sid $_ }) } }
            }
            default { @{ Operator = 'Equals'; Value = $setting.Value } }
        }
        $expect.Profiles = @($Name)
        $overridden = @($setting.Overridden | Select-Object -Unique)
        if ($overridden.Count -gt 0) { $overriddenCount++ }
        $reference = 'GPO "{0}"' -f $setting.GpoName
        if ($overridden.Count -gt 0) { $reference += '; overrides: ' + ($overridden -join ', ') }
        if ($setting.Conditional) { $reference += '; conditional (security or WMI filter)' }
        $id = '{0}:{1}' -f $Name, $key
        $rule.Add([pscustomobject]@{
                Id = $id; Title = $setting.Display; Category = $category[$setting.Kind]; Roles = @($ouRole); Severity = 'Medium'
                DomainLevelOnly = $domainLevel; MatchType = $setting.Kind; Key = $key; Match = (ConvertTo-GPOBenchmarkMatch -Setting $setting)
                Expect = @(ConvertTo-GPOBenchmarkExpectation -Expect ([pscustomobject]$expect) -RuleId $id)
                Remediation = ('Set the value in the GPO "{0}".' -f $setting.GpoName); Reference = $reference; Origin = ('Effective policy: {0}' -f $Name)
            })
    }
    $order = @($policy | Where-Object { $_.State -ne 'NotApplied' } | Sort-Object { [int]$_.Precedence } | ForEach-Object { '{0}{1}' -f $_.GpoName, $(if ($_.State -eq 'Conditional') { ' (conditional)' } else { '' }) })
    $description = 'Generated by New-GPOBenchmarkCatalog from the effective policy of "{0}" ({1}) in the run {2} of {3}. GPOs in precedence order: {4}. Every check expects exactly the value that wins.' -f
    $ou, $ouRole, $runInput.Run.Label, $runInput.Run.Domain, $(if ($order.Count -gt 0) { $order -join ' > ' } else { '(none)' })
    if ($description.Length -gt 1500) { $description = $description.Substring(0, 1497) + '...' }
    [pscustomobject]@{ Rule = $rule.ToArray(); Description = $description; Conditional = $conditional; Excluded = $excluded; Overridden = $overriddenCount; Ou = $ou; Role = $ouRole }
}

function New-GPOBenchmarkCatalog {
    <#
    .SYNOPSIS
        Creates a benchmark catalog file (JSON) from a Microsoft security baseline, a DISA STIG or the effective policy of your own GPOs.
    .DESCRIPTION
        Converts the sources into the catalog format that Invoke-GPOSecurityBenchmark reads with -CatalogPath,
        so that you can keep, edit, version and share them and update them when a new baseline or STIG version is published.
        Three sources, which are three parameter sets:
        -BaselinePath: the GPO backups of a security baseline (for example the Microsoft Security Compliance Toolkit). Every computer setting
        that a benchmark can test becomes a check that expects exactly the baseline value; the GPO name decides the role.
        -StigPath: the XCCDF file of a DISA STIG, or the ZIP from public.cyber.mil. Registry values, audit subcategories, user rights and
        account policies become checks (CAT I, II, III become High, Medium, Low). Rules that cannot be tested with Group Policy are written
        to a CSV next to the catalog with the reason, so you know what stays a manual check.
        -RunPath: a customer baseline from the effective policy. In a documentation run (New-GPODocumentation) the GPOs of an OU are resolved in precedence
        order, for example a Microsoft baseline first and the customer's own GPOs that improve or override it; the winning value of every testable setting
        becomes a check that expects exactly that value. The reference of a check names the GPO that wins and the GPOs it overrides.
        The catalog is not written when no check could be created; an existing file is only replaced with -Force.
        Use the result with: Invoke-GPOSecurityBenchmark -CatalogPath <file> -Profile <Name>.
    .PARAMETER BaselinePath
        Folder with the extracted baseline (the folder that contains the GPO backups, found by their gpreport.xml).
    .PARAMETER StigPath
        XCCDF file (*-xccdf.xml), folder or the STIG ZIP of one STIG.
    .PARAMETER RunPath
        Run folder of New-GPODocumentation (needs Settings.csv, Inventory.csv, EffectivePolicy.csv and LinkTargets.csv). The effective policy of one OU of it becomes the catalog.
    .PARAMETER TargetOu
        With -RunPath: distinguished name of the OU whose effective policy is converted, for example the OU of the domain controllers or of the member servers. Default: the Domain Controllers OU.
    .PARAMETER Role
        With -RunPath: DomainController or MemberServer. Default: DomainController for the Domain Controllers OU, otherwise MemberServer. For a domain controller the account policy counts only from GPOs linked at the domain.
    .PARAMETER ExcludeConditional
        With -RunPath: leave out settings that only come from a conditional GPO (security filtering or WMI filter), because they do not apply to every system of the OU.
    .PARAMETER Name
        Profile name of the new catalog, for example MS-WS2025 or STIG-WS2025. Letters, digits, dot, plus and hyphen; it is the name for -Profile and part of the file name.
    .PARAMETER OutputPath
        File (*.json) or folder for the catalog. A folder gets <Name>.catalog.json. Default: the current folder.
    .PARAMETER Force
        Replaces an existing catalog file.
    .OUTPUTS
        System.Management.Automation.PSCustomObject with Name, Path, Source, Rules, Skipped, SkippedPath and Conditional
    .EXAMPLE
        New-GPOBenchmarkCatalog -BaselinePath D:\Baselines\WS2025 -Name MS-WS2025 -OutputPath D:\Catalogs

        Converts the GPO backups of the Microsoft Windows Server 2025 baseline into D:\Catalogs\MS-WS2025.catalog.json.
    .EXAMPLE
        New-GPOBenchmarkCatalog -StigPath D:\Downloads\U_MS_Windows_Server_2025_STIG.zip -Name STIG-WS2025 -OutputPath D:\Catalogs
        Invoke-GPOSecurityBenchmark -RunPath D:\Docs\corp.local\20261209-080000 -CatalogPath D:\Catalogs\STIG-WS2025.catalog.json -Profile STIG-WS2025

        Imports a DISA STIG and rates a documentation run against it; the rules that cannot be tested are in STIG-WS2025.catalog.skipped.csv.
    .EXAMPLE
        New-GPOBenchmarkCatalog -RunPath D:\Docs\corp.local\20261209-080000 -Name CUST-DC -OutputPath D:\Catalogs
        Invoke-GPOSecurityBenchmark -Computer DC01, DC02 -CatalogPath D:\Catalogs\CUST-DC.catalog.json -Profile CUST-DC -ReadSystemState

        Turns the effective policy of the Domain Controllers OU (Microsoft baseline plus the customer's own GPOs, precedence resolved) into the customer baseline CUST-DC and tests the domain controllers live against it.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory, ParameterSetName = 'Baseline')]
        [string]$BaselinePath,

        [Parameter(Mandatory, ParameterSetName = 'Stig')]
        [string]$StigPath,

        [Parameter(Mandatory, ParameterSetName = 'Effective')]
        [string]$RunPath,

        [Parameter(ParameterSetName = 'Effective')]
        [string]$TargetOu,

        [Parameter(ParameterSetName = 'Effective')]
        [ValidateSet('DomainController', 'MemberServer')]
        [string]$Role,

        [Parameter(ParameterSetName = 'Effective')]
        [switch]$ExcludeConditional,

        [Parameter(Mandatory)]
        [ValidatePattern('^[A-Za-z0-9][A-Za-z0-9._+-]*$')]
        [string]$Name,

        [string]$OutputPath,

        [switch]$Force
    )

    $skipped = @()
    $conditionalCount = 0
    if ($PSCmdlet.ParameterSetName -eq 'Stig') {
        $converted = ConvertFrom-GPOStig -Path $StigPath -Name $Name
        $rule = @($converted.Rule)
        $skipped = @($converted.Skipped)
        $source = 'Stig'
        $description = 'Generated by New-GPOBenchmarkCatalog from the DISA STIG "{0}" ({1}). Rules that cannot be tested with Group Policy are not part of it.' -f $converted.Title, $converted.Release
        $origin = $StigPath
    } elseif ($PSCmdlet.ParameterSetName -eq 'Effective') {
        $effectiveParameter = @{ Path = $RunPath; Name = $Name; ExcludeConditional = $ExcludeConditional }
        if ($TargetOu) { $effectiveParameter.TargetOu = $TargetOu }
        if ($Role) { $effectiveParameter.Role = $Role }
        $converted = ConvertFrom-GPOEffectivePolicy @effectiveParameter
        $rule = @($converted.Rule)
        $conditionalCount = $converted.Conditional
        $source = 'Effective'
        $description = $converted.Description
        $origin = $RunPath
    } else {
        $rule = @(ConvertFrom-GPOBaseline -Path $BaselinePath -Name $Name)
        $source = 'Baseline'
        $description = 'Generated by New-GPOBenchmarkCatalog from the GPO backups of the baseline in "{0}". Every check expects exactly the value of the baseline.' -f (Split-Path -Path $BaselinePath -Leaf)
        $origin = $BaselinePath
    }
    if ($rule.Count -eq 0) { throw "No check could be created from '$origin'. Nothing was written." }

    $target = if ($OutputPath) { $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputPath) } else { (Get-Location).ProviderPath }
    if ($target -notmatch '\.json$') { $target = Join-Path $target ('{0}.catalog.json' -f $Name) }
    if ((Test-Path -LiteralPath $target) -and -not $Force) { throw "The catalog '$target' already exists. Use -Force to replace it." }
    $skippedPath = [System.IO.Path]::ChangeExtension($target, '.skipped.csv')

    if ($PSCmdlet.ShouldProcess($target, "Write the benchmark catalog '$Name' with $($rule.Count) checks")) {
        $null = New-Item -ItemType Directory -Path (Split-Path -Path $target -Parent) -Force
        Write-Utf8File -Path $target -Content (ConvertTo-GPOBenchmarkCatalogDocument -Name $Name -Description $description -Rule $rule)
        if ($skipped.Count -gt 0) {
            Write-CsvFile -Path $skippedPath -InputObject $skipped
        } elseif (Test-Path -LiteralPath $skippedPath) {
            Remove-Item -LiteralPath $skippedPath -Force
        }
    }
    Write-Verbose ('{0} checks written, {1} rules not converted.' -f $rule.Count, $skipped.Count)
    [pscustomobject]@{
        Name = $Name; Path = $target; Source = $source; Rules = $rule.Count; Skipped = $skipped.Count
        SkippedPath = $(if ($skipped.Count -gt 0) { $skippedPath } else { $null }); Conditional = $conditionalCount
    }
}

function Import-GPOBenchmarkDeviation {
    <#
    .SYNOPSIS
        Reads the deviation register: documented, justified deviations from a benchmark.
    .DESCRIPTION
        CSV (semicolon or comma) with the columns RuleId and Reason and the optional columns Target (computer or OU name, default *),
        Profile (default *), ApprovedBy and ExpiresOn (a date). A deviation whose ExpiresOn lies in the past is Expired and no longer
        counts.
    .PARAMETER Path
        CSV file.
    .OUTPUTS
        System.Management.Automation.PSCustomObject
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][string]$Path)

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw "The deviation file '$Path' does not exist." }
    $firstLine = Get-Content -LiteralPath $Path -TotalCount 1 -Encoding UTF8
    $delimiter = if ($firstLine -match ';') { ';' } else { ',' }
    $rows = @(Import-Csv -LiteralPath $Path -Delimiter $delimiter -Encoding UTF8)
    foreach ($column in 'RuleId', 'Reason') {
        if ($rows.Count -gt 0 -and -not $rows[0].PSObject.Properties[$column]) { throw "The deviation file '$Path' needs the column '$column'." }
    }
    foreach ($row in $rows) {
        $expires = $null
        $text = [string](Get-GPOBenchmarkJsonValue $row 'ExpiresOn' '')
        if ($text) {
            $date = [datetime]::MinValue
            if (-not [datetime]::TryParse($text, [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::None, [ref]$date) -and
                -not [datetime]::TryParse($text, [System.Globalization.CultureInfo]::GetCultureInfo('de-DE'), [System.Globalization.DateTimeStyles]::None, [ref]$date)) {
                throw "The deviation '$($row.RuleId)' has an unreadable ExpiresOn '$text'."
            }
            $expires = $date
        }
        [pscustomobject]@{
            RuleId = [string]$row.RuleId; Target = [string](Get-GPOBenchmarkJsonValue $row 'Target' '*'); Profile = [string](Get-GPOBenchmarkJsonValue $row 'Profile' '*')
            Reason = [string]$row.Reason; ApprovedBy = [string](Get-GPOBenchmarkJsonValue $row 'ApprovedBy' ''); ExpiresOn = $expires
            Expired = [bool]($null -ne $expires -and $expires.Date -lt (Get-Date).Date)
        }
    }
}

function Select-GPOBenchmarkExpectation {
    # The expectation of a rule for a profile; a profile falls back to its parent (CIS-L2 to CIS-L1). $null = the rule is not part of the profile.
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Rule, [Parameter(Mandatory)][string]$Profile)

    $candidate = $Profile
    while ($candidate) {
        $hit = @($Rule.Expect | Where-Object { $_.Profiles -contains $candidate })
        if ($hit.Count -gt 0) { return $hit[0] }
        $candidate = $script:BenchmarkProfileParent[$candidate]
    }
    $null
}

function Invoke-GPOBenchmarkTarget {
    <#
    .SYNOPSIS
        Evaluates all rules of the requested profiles for one computer or OU.
    .DESCRIPTION
        The effective settings come from the GPOs that apply to the target (Get-GPOAppliedPolicy), the first GPO in
        precedence order wins. Rules of another server role are skipped. Account policy rules of a domain controller only
        count settings from GPOs linked at the domain. A deviation of the register turns a Fail or NotConfigured into Accepted.
        One result row per target, profile and rule.
    .PARAMETER Target
        Object with Name, Kind (Computer or OU) and Role (DomainController or MemberServer).
    .PARAMETER Policy
        Rows of Get-GPOAppliedPolicy for the target.
    .PARAMETER SettingsByGpoId
        Hashtable: GPO id (lower case) to the setting rows of the GPO.
    .PARAMETER Rule
        Rules (Get-GPOBenchmarkCatalog, ConvertFrom-GPOBaseline).
    .PARAMETER Profile
        Profiles to evaluate.
    .PARAMETER DomainDn
        Distinguished name of the domain (for the domain level rule of a domain controller).
    .PARAMETER Deviation
        Output of Import-GPOBenchmarkDeviation.
    .OUTPUTS
        System.Management.Automation.PSCustomObject
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][pscustomobject]$Target,
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Policy,
        [Parameter(Mandatory)][hashtable]$SettingsByGpoId,
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Rule,
        [Parameter(Mandatory)][string[]]$Profile,
        [string]$DomainDn,
        [AllowEmptyCollection()][object[]]$Deviation = @()
    )

    $all = Get-GPOBenchmarkEffectiveSetting -Policy $Policy -SettingsByGpoId $SettingsByGpoId
    $domainOnly = if ($Target.Role -eq 'DomainController' -and $DomainDn) { Get-GPOBenchmarkEffectiveSetting -Policy $Policy -SettingsByGpoId $SettingsByGpoId -OnlyLinkedAt $DomainDn } else { $all }
    foreach ($profileName in $Profile) {
        foreach ($entry in $Rule) {
            if ($Target.Role -notin $entry.Roles) { continue }
            $expect = Select-GPOBenchmarkExpectation -Rule $entry -Profile $profileName
            if (-not $expect) { continue }
            $map = if ($entry.DomainLevelOnly) { $domainOnly } else { $all }
            $setting = $map[$entry.Key]
            $note = ''
            if ($setting) {
                $check = Test-GPOBenchmarkExpectation -Expect $expect -Setting $setting
                $status = if ($check.Pass) { 'Pass' } else { 'Fail' }
                $actualText = $check.Actual
                $expected = $check.Expected
                $source = $setting.GpoName
                $overridden = @($setting.Overridden | Select-Object -Unique) -join '; '
                $conditional = $setting.Conditional
            } else {
                $blank = [pscustomobject]@{ Key = $entry.Key; Kind = $entry.MatchType; Value = $null; Members = @(); MemberNames = @(); Display = '' }
                $expected = (Test-GPOBenchmarkExpectation -Expect $expect -Setting $blank).Expected
                $status = 'NotConfigured'
                $actualText = '(not configured)'
                $source = ''
                $overridden = ''
                $conditional = $false
                if ($entry.DomainLevelOnly -and $all.ContainsKey($entry.Key)) {
                    $note = 'Set only in a GPO of the domain controller OU: account policies of domain accounts count only from a GPO linked at the domain.'
                }
            }

            $deviationReason = ''
            if ($status -ne 'Pass') {
                $hit = @($Deviation | Where-Object {
                        $_.RuleId -eq $entry.Id -and $_.Target -in '*', $Target.Name -and $_.Profile -in '*', $profileName
                    })
                $active = @($hit | Where-Object { -not $_.Expired })
                if ($active.Count -gt 0) {
                    $status = 'Accepted'
                    $deviationReason = $active[0].Reason + $(if ($active[0].ApprovedBy) { ' (' + $active[0].ApprovedBy + ')' } else { '' })
                } elseif ($hit.Count -gt 0) {
                    $note = (($note + ' The justified deviation has expired.').Trim())
                }
            }
            [pscustomobject]@{
                Target = $Target.Name; TargetType = $Target.Kind; Role = $Target.Role; Profile = $profileName; RuleId = $entry.Id
                Category = $entry.Category; Title = $entry.Title; Severity = $entry.Severity; Weight = [int]$script:BenchmarkWeight[$entry.Severity]
                Status = $status; Compliant = [int]($status -in 'Pass', 'Accepted'); Expected = $expected; Actual = $actualText
                SourceGpo = $source; OverriddenGpo = $overridden; Conditional = [bool]$conditional; Reference = $(if ($expect.Reference) { $expect.Reference } else { $entry.Reference })
                DeviationReason = $deviationReason; Note = $note; Setting = $entry.Key; Origin = $entry.Origin
                Remediation = $(if ($entry.Remediation) { $entry.Remediation } else { 'Sollwert setzen: {0}' -f $expected })
            }
        }
    }
}

#region System state (secedit, auditpol, registry, services as seen by the system itself)

# Runs ON the target computer (remoting or locally) and returns raw data only; the module is not installed there. Needs an elevated session:
# secedit /export and auditpol /backup fail without administrator rights (exit codes 740 and 1314). auditpol /backup is used instead of
# "/get /r" because it adds the subcategory GUID and a numeric value, so the result does not depend on the display language.
$script:GPOSystemStateCollector = {
    param($Registry, $Service)

    $ErrorActionPreference = 'Stop'
    $principal = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
    if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        throw 'Local administrator rights in an elevated session are required (secedit and auditpol are denied otherwise).'
    }
    $folder = Join-Path ([IO.Path]::GetTempPath()) ('GPODoc-' + [guid]::NewGuid().ToString('N'))
    $null = New-Item -ItemType Directory -Path $folder
    try {
        $system32 = Join-Path $env:SystemRoot 'System32'
        $inf = Join-Path $folder 'secedit.inf'
        $null = & (Join-Path $system32 'secedit.exe') /export /cfg $inf /areas SECURITYPOLICY USER_RIGHTS /quiet 2>&1
        if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $inf)) { throw "secedit /export failed (exit code $LASTEXITCODE)." }
        $secedit = [IO.File]::ReadAllText($inf, [Text.Encoding]::Unicode)

        $csv = Join-Path $folder 'auditpol.csv'
        $null = & (Join-Path $system32 'auditpol.exe') /backup "/file:$csv" 2>&1
        if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $csv)) { throw "auditpol /backup failed (exit code $LASTEXITCODE)." }
        $audit = [IO.File]::ReadAllText($csv, [Text.Encoding]::GetEncoding(28591))

        # Rights of accounts that secedit lists by (localized) name instead of SID are translated to SIDs here, on the system that knows them.
        $sidMap = [System.Collections.Generic.List[object]]::new()
        $seen = @{}
        $section = [regex]::Match($secedit, '(?ms)^\[Privilege Rights\]\s*\r?\n(?<body>.*?)(?=^\[|\z)')
        if ($section.Success) {
            foreach ($line in ($section.Groups['body'].Value -split '\r?\n')) {
                $index = $line.IndexOf('=')
                if ($index -lt 1) { continue }
                foreach ($token in ($line.Substring($index + 1) -split ',')) {
                    $name = $token.Trim()
                    if (-not $name -or $name.StartsWith('*') -or $seen.ContainsKey($name)) { continue }
                    $seen[$name] = $true
                    try {
                        $sid = ([Security.Principal.NTAccount]$name).Translate([Security.Principal.SecurityIdentifier]).Value
                        $sidMap.Add([pscustomobject]@{ Name = $name; Sid = $sid })
                    } catch {
                        Write-Verbose "The account '$name' could not be translated to a SID: $($_.Exception.Message)"
                    }
                }
            }
        }

        $base = [Microsoft.Win32.RegistryKey]::OpenBaseKey([Microsoft.Win32.RegistryHive]::LocalMachine, [Microsoft.Win32.RegistryView]::Registry64)
        $registryRow = [System.Collections.Generic.List[object]]::new()
        foreach ($request in @($Registry)) {
            $found = $false
            $kind = ''
            $value = $null
            $key = $base.OpenSubKey([string]$request.SubKey)
            if ($key) {
                try {
                    $valueName = [string]$request.ValueName
                    $actual = @($key.GetValueNames() | Where-Object { [string]::Equals($_, $valueName, [StringComparison]::OrdinalIgnoreCase) })
                    if ($actual.Count -gt 0) {
                        $found = $true
                        $kind = [string]$key.GetValueKind($actual[0])
                        $data = $key.GetValue($actual[0], $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
                        $value = switch ($kind) {
                            'DWord' { $number = [int64]$data; if ($number -lt 0) { $number += 4294967296 }; $number }
                            'QWord' { [int64]$data }
                            'MultiString' { @($data) -join ',' }
                            'Binary' { (@($data) | ForEach-Object { '{0:x2}' -f $_ }) -join '' }
                            default { [string]$data }
                        }
                    }
                } finally { $key.Close() }
            }
            $registryRow.Add([pscustomobject]@{ Key = [string]$request.Key; Found = $found; Kind = $kind; Value = $value })
        }
        $base.Close()

        $wanted = @{}
        foreach ($name in @($Service)) { $wanted[([string]$name).ToLowerInvariant()] = $true }
        $serviceRow = @()
        if ($wanted.Count -gt 0) {
            $serviceRow = @(Get-CimInstance -ClassName Win32_Service | Where-Object { $wanted.ContainsKey($_.Name.ToLowerInvariant()) } |
                    ForEach-Object { [pscustomobject]@{ Name = [string]$_.Name; StartMode = [string]$_.StartMode } })
        }
        [pscustomobject]@{
            ComputerName = [string]$env:COMPUTERNAME; Culture = [string][Globalization.CultureInfo]::CurrentUICulture.Name
            Secedit = $secedit; Audit = $audit; SidMap = $sidMap.ToArray(); Registry = $registryRow.ToArray(); Service = $serviceRow
        }
    } finally {
        Remove-Item -LiteralPath $folder -Recurse -Force -ErrorAction SilentlyContinue
    }
}

function Get-GPOSystemStateRequest {
    <#
    .SYNOPSIS
        Lists the registry values and services that the rules need from a system.
    .DESCRIPTION
        Registry rules (HKLM) and service rules are read live from the system. Account policy, user rights and the audit policy come
        from secedit and auditpol in any case.
    .PARAMETER Rule
        Benchmark rules (Get-GPOBenchmarkCatalog, ConvertFrom-GPOBaseline).
    .OUTPUTS
        System.Management.Automation.PSCustomObject with Registry (Key, SubKey, ValueName) and Service (names)
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Rule)

    $registry = @{}
    $service = @{}
    foreach ($entry in $Rule) {
        $key = [string]$entry.Key
        if ($key.StartsWith('reg:hklm\', [System.StringComparison]::OrdinalIgnoreCase)) {
            $path = $key.Substring('reg:hklm\'.Length)
            $slash = $path.LastIndexOf('\')
            if ($slash -lt 1) { continue }
            $registry[$key] = [pscustomobject]@{ Key = $key; SubKey = $path.Substring(0, $slash); ValueName = $path.Substring($slash + 1) }
        } elseif ($key.StartsWith('service:', [System.StringComparison]::OrdinalIgnoreCase)) {
            $service[$key.Substring('service:'.Length)] = $true
        }
    }
    [pscustomobject]@{ Registry = @($registry.Values); Service = @($service.Keys) }
}

function ConvertFrom-GPOSecedit {
    <#
    .SYNOPSIS
        Turns the INF file of "secedit /export" into normalized settings with the same keys as the GPO settings.
    .DESCRIPTION
        [System Access] becomes sys: and account: settings (the GPO report lists some of them under either name), [Kerberos Policy]
        becomes account: settings and [Privilege Rights] becomes right: settings with the member SIDs. A privilege that is not listed
        has no member. Accounts that secedit lists by name are resolved with the name to SID map the collector made on the system.
    .PARAMETER Text
        Content of the exported INF file.
    .PARAMETER SidMap
        Objects with Name and Sid for accounts that appear by name.
    .OUTPUTS
        System.Collections.Hashtable (key to setting)
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)][AllowEmptyString()][string]$Text,
        [AllowEmptyCollection()][object[]]$SidMap = @()
    )

    $map = @{}
    $nameToSid = @{}
    foreach ($entry in $SidMap) {
        if ($entry.Name -and $entry.Sid) { $nameToSid[([string]$entry.Name).ToLowerInvariant()] = [string]$entry.Sid }
    }
    $section = ''
    foreach ($raw in ($Text -split '\r?\n')) {
        $line = $raw.Trim()
        if (-not $line -or $line.StartsWith(';')) { continue }
        if ($line -match '^\[(.+)\]$') { $section = $Matches[1]; continue }
        $index = $line.IndexOf('=')
        if ($index -lt 1) { continue }
        $name = $line.Substring(0, $index).Trim()
        $value = $line.Substring($index + 1).Trim()
        $lower = $name.ToLowerInvariant()
        if ($section -eq 'System Access' -or $section -eq 'Kerberos Policy') {
            $typed = $null
            if (-not $value.StartsWith('"')) { $typed = ConvertTo-GPOBenchmarkNumber $value }
            $content = if ($null -ne $typed) { $typed } else { $value.Trim('"') }
            $map['account:' + $lower] = New-GPOBenchmarkSetting -Key ('account:' + $lower) -Kind 'Account' -Value $content -Display $name
            if ($section -eq 'System Access') {
                $map['sys:' + $lower] = New-GPOBenchmarkSetting -Key ('sys:' + $lower) -Kind 'SysAccess' -Value $content -Display $name
            }
        } elseif ($section -eq 'Privilege Rights') {
            $sid = [System.Collections.Generic.List[string]]::new()
            $label = [System.Collections.Generic.List[string]]::new()
            foreach ($token in ($value -split ',')) {
                $item = $token.Trim()
                if (-not $item) { continue }
                if ($item.StartsWith('*')) {
                    $sid.Add($item.Substring(1))
                    $label.Add((Get-GPOSidDisplayName -Sid $item.Substring(1)))
                } elseif ($nameToSid.ContainsKey($item.ToLowerInvariant())) {
                    $sid.Add($nameToSid[$item.ToLowerInvariant()])
                    $label.Add($item)
                } else {
                    $sid.Add($item)
                    $label.Add($item)
                }
            }
            $map['right:' + $lower] = New-GPOBenchmarkSetting -Key ('right:' + $lower) -Kind 'Right' -Value ($sid -join ',') -Member $sid.ToArray() -MemberName $label.ToArray() -Display $name
        }
    }
    $map
}

function ConvertFrom-GPOAuditpol {
    <#
    .SYNOPSIS
        Turns the CSV file of "auditpol /backup" into audit settings (key audit:{guid}, value 0 to 3).
    .DESCRIPTION
        Language independent: only the subcategory GUID and the numeric value in the last column are used, never the localized names,
        headers or texts. 0 = no auditing, 1 = success, 2 = failure, 3 = success and failure. The first row of a GUID wins.
    .PARAMETER Text
        Content of the backup file.
    .OUTPUTS
        System.Collections.Hashtable (key to setting)
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Text)

    $map = @{}
    $pattern = '(\{[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}\}),[^,]*,[^,]*,(\d+)\s*$'
    foreach ($line in ($Text -split '\r?\n')) {
        $match = [regex]::Match($line, $pattern)
        if (-not $match.Success) { continue }
        $key = 'audit:' + $match.Groups[1].Value.ToLowerInvariant()
        if ($map.ContainsKey($key)) { continue }
        $map[$key] = New-GPOBenchmarkSetting -Key $key -Kind 'Audit' -Value ([int64]([int]$match.Groups[2].Value -band 3)) -Display $match.Groups[1].Value
    }
    $map
}

function ConvertTo-GPOSystemState {
    <#
    .SYNOPSIS
        Turns the raw data of the collector into settings with the same keys as the GPO settings.
    .PARAMETER Raw
        Output of the collector (Secedit, Audit, SidMap, Registry, Service).
    .OUTPUTS
        System.Collections.Hashtable (key to setting)
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param([Parameter(Mandatory)]$Raw)

    $map = ConvertFrom-GPOSecedit -Text ([string]$Raw.Secedit) -SidMap @($Raw.SidMap)
    $audit = ConvertFrom-GPOAuditpol -Text ([string]$Raw.Audit)
    foreach ($key in $audit.Keys) { $map[$key] = $audit[$key] }
    foreach ($row in @($Raw.Registry)) {
        if (-not $row.Found) { continue }
        $content = if ([string]$row.Kind -in 'DWord', 'QWord') { ConvertTo-GPOBenchmarkNumber $row.Value } else { [string]$row.Value }
        $map[[string]$row.Key] = New-GPOBenchmarkSetting -Key ([string]$row.Key) -Kind 'Registry' -Value $content -Display ([string]$row.Key)
    }
    foreach ($row in @($Raw.Service)) {
        $mode = switch ([string]$row.StartMode) { 'Auto' { 'Automatic' } default { [string]$row.StartMode } }
        $key = 'service:' + ([string]$row.Name).ToLowerInvariant()
        $map[$key] = New-GPOBenchmarkSetting -Key $key -Kind 'Service' -Value $mode -Display ([string]$row.Name)
    }
    $map
}

function Get-GPOSystemState {
    <#
    .SYNOPSIS
        Reads the effective security settings of one computer from the computer itself.
    .DESCRIPTION
        Runs the collector on the computer (PowerShell remoting, or directly when it is the local computer) and normalizes the result.
        Needs local administrator rights on the computer: secedit and auditpol are denied otherwise. A failure (not reachable, access
        denied) does not throw; Ok is $false and Error says why, so a benchmark can continue with the other computers.
    .PARAMETER ComputerName
        Computer name or DNS host name.
    .PARAMETER Rule
        Benchmark rules; they decide which registry values and services are read.
    .PARAMETER Credential
        Administrator account for the remoting connection (default: the current user).
    .OUTPUTS
        System.Management.Automation.PSCustomObject with Computer, Ok, Error and Setting
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$ComputerName,
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Rule,
        [pscredential]$Credential
    )

    $short = ($ComputerName.Trim() -split '\.')[0]
    try {
        $request = Get-GPOSystemStateRequest -Rule $Rule
        if ($short -ieq $env:COMPUTERNAME) {
            $raw = & $script:GPOSystemStateCollector $request.Registry $request.Service
        } else {
            $parameters = @{ ComputerName = $ComputerName; ScriptBlock = $script:GPOSystemStateCollector; ArgumentList = @($request.Registry, $request.Service); ErrorAction = 'Stop' }
            if ($Credential) { $parameters.Credential = $Credential }
            $raw = Invoke-Command @parameters
        }
        [pscustomobject]@{ Computer = $short; Ok = $true; Error = ''; Setting = (ConvertTo-GPOSystemState -Raw $raw) }
    } catch {
        [pscustomobject]@{ Computer = $short; Ok = $false; Error = (([string]$_.Exception.Message) -replace '\s+', ' ').Trim(); Setting = @{} }
    }
}

function Add-GPOBenchmarkSystemResult {
    <#
    .SYNOPSIS
        Adds the view of the system itself to the benchmark result rows of a computer.
    .DESCRIPTION
        Evaluates every check against the setting that the system really has (Get-GPOSystemState) and adds three columns to the row:
        SystemStatus (Pass, Fail, NotConfigured, Accepted, or NotRead when the system could not be read), SystemActual (the value on the system)
        and Consistency, which compares the GPO view with the system view: Confirmed (GPO and system meet the check), Drift (the GPO
        meets it, the system does not: the GPO does not take effect), SystemBetter (the GPO does not meet it, the system does: default
        or local setting) and Gap (neither does). Documented deviations turn a failed system check into Accepted as well.
    .PARAMETER Result
        Rows of Invoke-GPOBenchmarkTarget for one computer.
    .PARAMETER State
        Output of Get-GPOSystemState.
    .PARAMETER Rule
        The rules that were evaluated.
    .PARAMETER Deviation
        Output of Import-GPOBenchmarkDeviation.
    .PARAMETER TargetName
        Name of the computer (matches the Target column of the deviation register).
    .OUTPUTS
        System.Management.Automation.PSCustomObject (the rows, extended)
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Result,
        [Parameter(Mandatory)][pscustomobject]$State,
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Rule,
        [AllowEmptyCollection()][object[]]$Deviation = @(),
        [Parameter(Mandatory)][string]$TargetName
    )

    $ruleById = @{}
    foreach ($entry in $Rule) { if (-not $ruleById.ContainsKey([string]$entry.Id)) { $ruleById[[string]$entry.Id] = $entry } }
    foreach ($row in $Result) {
        $status = 'NotRead'
        $actual = ''
        $consistency = ''
        if (-not $State.Ok) {
            $actual = 'not read: ' + $State.Error
        } elseif (-not $ruleById.ContainsKey([string]$row.RuleId)) {
            $actual = 'not read: unknown rule'
        } else {
            $entry = $ruleById[[string]$row.RuleId]
            $expect = Select-GPOBenchmarkExpectation -Rule $entry -Profile ([string]$row.Profile)
            $setting = $State.Setting[$entry.Key]
            if (-not $setting -and $entry.MatchType -eq 'Right') { $setting = New-GPOBenchmarkSetting -Key $entry.Key -Kind 'Right' -Value '' }
            if (-not $expect) {
                $actual = 'not read: no expectation for the profile'
            } elseif ($setting) {
                $check = Test-GPOBenchmarkExpectation -Expect $expect -Setting $setting
                $status = if ($check.Pass) { 'Pass' } else { 'Fail' }
                $actual = $check.Actual
            } else {
                $status = 'NotConfigured'
                $actual = '(not set on the system)'
            }
            if ($status -in 'Fail', 'NotConfigured') {
                $hit = @($Deviation | Where-Object { $_.RuleId -eq $row.RuleId -and $_.Target -in '*', $TargetName -and $_.Profile -in '*', $row.Profile -and -not $_.Expired })
                if ($hit.Count -gt 0) { $status = 'Accepted' }
            }
        }
        if ($status -ne 'NotRead') {
            $gpoMet = [bool]($row.Status -eq 'Pass')
            $systemMet = [bool]($status -eq 'Pass')
            $consistency = if ($gpoMet -and $systemMet) { 'Confirmed' } elseif ($gpoMet) { 'Drift' } elseif ($systemMet) { 'SystemBetter' } else { 'Gap' }
        }
        $row | Add-Member -NotePropertyName 'SystemStatus' -NotePropertyValue $status -Force
        $row | Add-Member -NotePropertyName 'SystemActual' -NotePropertyValue $actual -Force
        $row | Add-Member -NotePropertyName 'Consistency' -NotePropertyValue $consistency -Force
        $row
    }
}

#endregion

function Get-GPOBenchmarkScore {
    <#
    .SYNOPSIS
        Computes the score per target and profile, overall and per category.
    .DESCRIPTION
        Every check counts with its severity weight (High 3, Medium 2, Low 1). Score is the weighted share of Pass and Accepted
        checks of all checks (NotConfigured counts against it); ScoreConfigured leaves the NotConfigured checks out and
        measures only what the GPOs configure. Grade: A from 90, B from 75, C from 60, D from 40, otherwise E.
    .PARAMETER Result
        Rows of Invoke-GPOBenchmarkTarget.
    .OUTPUTS
        System.Management.Automation.PSCustomObject
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Result)

    $grade = {
        param($score)
        if ($null -eq $score) { return '-' }
        if ($score -ge 90) { 'A' } elseif ($score -ge 75) { 'B' } elseif ($score -ge 60) { 'C' } elseif ($score -ge 40) { 'D' } else { 'E' }
    }
    $summarize = {
        param($rows, $target, $profileName, $categoryName)
        $rows = @($rows)
        $weight = { param($status) $sum = 0; foreach ($r in @($rows | Where-Object { $_.Status -eq $status })) { $sum += [int]$r.Weight }; $sum }
        $wPass = & $weight 'Pass'; $wAccepted = & $weight 'Accepted'; $wNot = & $weight 'NotConfigured'; $wFail = & $weight 'Fail'
        $total = $wPass + $wAccepted + $wNot + $wFail
        $configured = $total - $wNot
        $score = if ($total -gt 0) { [math]::Round(100 * ($wPass + $wAccepted) / $total, 1) } else { $null }
        $scoreConfigured = if ($configured -gt 0) { [math]::Round(100 * ($wPass + $wAccepted) / $configured, 1) } else { $null }
        $summary = [pscustomobject]@{
            Target = $target.Target; TargetType = $target.TargetType; Role = $target.Role; Profile = $profileName; Category = $categoryName
            Checks = $rows.Count; Pass = @($rows | Where-Object Status -eq 'Pass').Count; Fail = @($rows | Where-Object Status -eq 'Fail').Count
            NotConfigured = @($rows | Where-Object Status -eq 'NotConfigured').Count; Accepted = @($rows | Where-Object Status -eq 'Accepted').Count
            Score = $score; ScoreConfigured = $scoreConfigured; Grade = (& $grade $score)
        }
        # View of the system itself (-ReadSystemState): the same weighted score over the settings read from the system.
        $systemRows = @($rows | Where-Object { $_.PSObject.Properties['SystemStatus'] -and $_.SystemStatus -in 'Pass', 'Fail', 'NotConfigured', 'Accepted' })
        if ($systemRows.Count -gt 0) {
            $systemWeight = { param($status) $sum = 0; foreach ($r in @($systemRows | Where-Object { $_.SystemStatus -eq $status })) { $sum += [int]$r.Weight }; $sum }
            $sTotal = (& $systemWeight 'Pass') + (& $systemWeight 'Accepted') + (& $systemWeight 'NotConfigured') + (& $systemWeight 'Fail')
            $systemScore = if ($sTotal -gt 0) { [math]::Round(100 * ((& $systemWeight 'Pass') + (& $systemWeight 'Accepted')) / $sTotal, 1) } else { $null }
            $summary | Add-Member -NotePropertyName 'SystemScore' -NotePropertyValue $systemScore
            $summary | Add-Member -NotePropertyName 'SystemGrade' -NotePropertyValue (& $grade $systemScore)
            $summary | Add-Member -NotePropertyName 'Drift' -NotePropertyValue @($systemRows | Where-Object { $_.Consistency -eq 'Drift' }).Count
        }
        $summary
    }
    foreach ($group in ($Result | Group-Object Target, Profile)) {
        $first = $group.Group[0]
        & $summarize $group.Group $first $first.Profile '(All)'
        foreach ($category in ($group.Group | Group-Object Category | Sort-Object Name)) {
            & $summarize $category.Group $first $first.Profile $category.Name
        }
    }
}

function Get-GPOOuPolicy {
    <#
    .SYNOPSIS
        GPOs that apply to the computers of an OU, without looking at a single computer.
    .DESCRIPTION
        Takes the effective order of the OU (links, Enforced, Block Inheritance) and marks what the OU model cannot decide:
        a disabled computer configuration means NotApplied; a GPO filtered to groups other than Authenticated Users, Everyone,
        Domain Computers (and, for domain controllers, Domain Controllers) and a GPO with a WMI filter are Conditional, because
        they apply only to some computers of the OU. Precedence is numbered again among the GPOs that apply or may apply.
    .PARAMETER TargetDn
        Distinguished name of the domain or OU.
    .PARAMETER EffectiveOrder
        Get-GPOEffectiveOrder or EffectivePolicy.csv.
    .PARAMETER Inventory
        Inventory objects (live, with Permissions) or the rows of Inventory.csv.
    .PARAMETER Role
        DomainController or MemberServer; decides which group counts as "all computers".
    .OUTPUTS
        System.Management.Automation.PSCustomObject
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$TargetDn,
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$EffectiveOrder,
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Inventory,
        [ValidateSet('DomainController', 'MemberServer')][string]$Role = 'MemberServer'
    )

    $byId = @{}
    foreach ($gpo in $Inventory) {
        $id = if ($gpo.PSObject.Properties['Id']) { [string]$gpo.Id } else { '' }
        if ($id) { $byId[$id.ToLowerInvariant()] = $gpo }
    }
    $broad = @('S-1-5-11', 'S-1-1-0', '*-515')
    if ($Role -eq 'DomainController') { $broad += @('*-516', 'S-1-5-9') }
    $broadName = @('Authenticated Users', 'Authentifizierte Benutzer', 'Everyone', 'Jeder', 'Domain Computers', 'Dom' + [char]0xE4 + 'nencomputer')

    $precedence = 0
    foreach ($row in @($EffectiveOrder | Where-Object { $_.Target -eq $TargetDn } | Sort-Object { [int]$_.Precedence })) {
        $gpo = $byId[([string]$row.GpoId).ToLowerInvariant()]
        $state = 'Applied'
        $reason = 'Linked at {0}' -f $row.LinkedAt
        if ($gpo) {
            $status = if ($gpo.PSObject.Properties['Status']) { [string]$gpo.Status } else { '' }
            $permission = @(if ($gpo.PSObject.Properties['Permissions']) { $gpo.Permissions })
            $apply = @(if ($gpo.PSObject.Properties['SecurityFiltering']) { $gpo.SecurityFiltering })
            $filterName = if ($gpo.PSObject.Properties['WmiFilterName']) { [string]$gpo.WmiFilterName } else { '' }
            if ($status -in 'AllSettingsDisabled', 'ComputerSettingsDisabled') {
                $state = 'NotApplied'
                $reason = 'The computer configuration of the GPO is disabled'
            } else {
                $filtered = $false
                $groups = ''
                if ($permission.Count -gt 0) {
                    $applyAce = @($permission | Where-Object { -not $_.Denied -and $_.Permission -in 'GpoApply', 'GpoCustom' })
                    $filtered = [bool](@($applyAce | Where-Object { $_.Sid -and (Test-GPOSidMatch -Sid $_.Sid -Pattern $broad) }).Count -eq 0)
                    $groups = (@($applyAce | ForEach-Object { $_.Name }) -join ', ')
                } elseif ($apply.Count -gt 0) {
                    $text = if ($apply.Count -eq 1 -and $apply[0] -match ',') { @($apply[0] -split ',\s*') } else { $apply }
                    $filtered = [bool](@($text | Where-Object { $_ -in $broadName }).Count -eq 0)
                    $groups = ($text -join ', ')
                }
                if ($filtered) {
                    $state = 'Conditional'
                    $reason = 'Security filtering: the GPO applies only to members of {0}' -f $groups
                }
                if ($filterName) {
                    $state = 'Conditional'
                    $reason = '{0}WMI filter "{1}" not evaluated' -f $(if ($filtered) { $reason + '; ' } else { '' }), $filterName
                }
            }
        }
        if ($state -ne 'NotApplied') { $precedence++ }
        [pscustomobject]@{
            Computer = $TargetDn; Precedence = $(if ($state -eq 'NotApplied') { 0 } else { $precedence }); GpoId = [string]$row.GpoId
            GpoName = [string]$row.GpoName; LinkedAt = [string]$row.LinkedAt; Enforced = [string]$row.Enforced; State = $state; Reason = $reason
        }
    }
}

function Get-GPOBenchmarkProfileName {
    # Profile names of the rules, plus profiles that fall back to a known parent (CIS-L2 includes CIS-L1 and has no tags of its own).
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Rule)

    $known = @($Rule | ForEach-Object { $_.Expect } | ForEach-Object { $_.Profiles } | Select-Object -Unique)
    foreach ($child in $script:BenchmarkProfileParent.Keys) {
        if ($script:BenchmarkProfileParent[$child] -in $known -and $child -notin $known) { $known += $child }
    }
    @($known | Sort-Object)
}

function New-GPOSettingReader {
    # Builds the settings reader in its own scope: GetNewClosure() in a caller would copy all of its variables, and Windows PowerShell 5.1
    # fails on validated parameters that are empty (for example -Computer).
    [CmdletBinding()]
    [OutputType([scriptblock])]
    param([Parameter(Mandatory)][hashtable]$Lookup, [switch]$AsArray)

    if ($AsArray) { { param($id) if ($Lookup.ContainsKey($id)) { $Lookup[$id].ToArray() } else { @() } }.GetNewClosure() }
    else { { param($id) if ($Lookup.ContainsKey($id)) { @($Lookup[$id]) } else { @() } }.GetNewClosure() }
}

function Assert-GPOBenchmarkProfile {
    [CmdletBinding()]
    param([Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Rule, [Parameter(Mandatory)][string[]]$Profile)

    $known = @(Get-GPOBenchmarkProfileName -Rule $Rule)
    foreach ($name in $Profile) {
        if ($name -notin $known) { throw "Unknown benchmark profile '$name'. Available: $($known -join ', ')." }
    }
}

function Invoke-GPOBenchmarkAssessment {
    <#
    .SYNOPSIS
        Resolves the applying GPOs of every target and evaluates the benchmark rules.
    .DESCRIPTION
        A target is either a computer (Get-GPOComputerContext object: full filter aware policy with
        Get-GPOAppliedPolicy) or an OU (Get-GPOOuPolicy). The settings of the GPOs are fetched through the
        -GetSetting script block, once per GPO, so a caller can read them from memory, from CSV files or live.
    .PARAMETER Computer
        Computer contexts (Get-GPOComputerContext).
    .PARAMETER TargetOu
        Distinguished names of OUs (or the domain) to evaluate as a whole.
    .PARAMETER Role
        Role of the OU targets (default: DomainController for OU=Domain Controllers, otherwise MemberServer) and, when
        given, the role of every computer.
    .PARAMETER GetSetting
        Script block that receives a GPO id (lower case) and returns the setting rows of the GPO.
    .PARAMETER ReadSystemState
        Also reads the effective settings from each computer target (Get-GPOSystemState) and adds SystemStatus, SystemActual and Consistency to its rows.
    .PARAMETER Credential
        Account for the remoting connection of -ReadSystemState.
    .OUTPUTS
        System.Management.Automation.PSCustomObject with Result, Score and Target
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [AllowEmptyCollection()][object[]]$Computer = @(),
        [AllowEmptyCollection()][string[]]$TargetOu = @(),
        [ValidateSet('DomainController', 'MemberServer')][string]$Role,
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Inventory,
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$EffectiveOrder,
        [Parameter(Mandatory)][string[]]$ContainerDn,
        [Parameter(Mandatory)][string]$DomainDn,
        [AllowEmptyCollection()][object[]]$WmiFilter = @(),
        [switch]$EvaluateWmi,
        [Parameter(Mandatory)][scriptblock]$GetSetting,
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Rule,
        [Parameter(Mandatory)][string[]]$Profile,
        [AllowEmptyCollection()][object[]]$Deviation = @(),
        [switch]$ReadSystemState,
        [pscredential]$Credential
    )

    Assert-GPOBenchmarkProfile -Rule $Rule -Profile $Profile
    $targets = [System.Collections.Generic.List[object]]::new()
    foreach ($context in $Computer) {
        $computerRole = if ($Role) { $Role } elseif ($context.IsDomainController) { 'DomainController' } else { 'MemberServer' }
        $policy = @(Get-GPOAppliedPolicy -Principal $context -EffectiveOrder $EffectiveOrder -ContainerDn $ContainerDn -Inventory $Inventory `
                -WmiFilter $WmiFilter -EvaluateWmi:$EvaluateWmi)
        $basis = if ($EvaluateWmi) { 'Computer: Modell aus dem AD mit Sicherheitsfilterung und WMI-Filter' } else { 'Computer: Modell aus dem AD mit Sicherheitsfilterung (WMI-Filter nicht ausgewertet)' }
        $address = if ($context.PSObject.Properties['DnsHostName'] -and $context.DnsHostName) { [string]$context.DnsHostName } else { [string]$context.Name }
        $targets.Add([pscustomobject]@{ Target = [pscustomobject]@{ Name = $context.Name; Kind = 'Computer'; Role = $computerRole; Basis = $basis; Address = $address }; Policy = $policy })
    }
    foreach ($dn in $TargetOu) {
        $ouRole = if ($Role) { $Role } elseif ($dn -match '^OU=Domain Controllers,') { 'DomainController' } else { 'MemberServer' }
        $policy = @(Get-GPOOuPolicy -TargetDn $dn -EffectiveOrder $EffectiveOrder -Inventory $Inventory -Role $ouRole)
        $name = ($dn -split '(?<!\\),')[0] -replace '^(OU|DC)=', ''
        $targets.Add([pscustomobject]@{
                Target = [pscustomobject]@{ Name = $name; Kind = 'OU'; Role = $ouRole; Basis = 'OU: Modell aus den Verkn&uuml;pfungen (GPOs mit Sicherheits- oder WMI-Filter z&auml;hlen als bedingt)' }
                Policy = $policy
            })
    }

    $cache = @{}
    foreach ($entry in $targets) {
        foreach ($row in @($entry.Policy | Where-Object { $_.State -ne 'NotApplied' })) {
            $id = ([string]$row.GpoId).ToLowerInvariant()
            if (-not $cache.ContainsKey($id)) { $cache[$id] = @(& $GetSetting $id) }
        }
    }
    $result = @(foreach ($entry in $targets) {
            $rows = @(Invoke-GPOBenchmarkTarget -Target $entry.Target -Policy $entry.Policy -SettingsByGpoId $cache -Rule $Rule -Profile $Profile -DomainDn $DomainDn -Deviation $Deviation)
            if ($ReadSystemState -and $entry.Target.Kind -eq 'Computer') {
                $state = Get-GPOSystemState -ComputerName $entry.Target.Address -Rule $Rule -Credential $Credential
                if ($state.Ok) {
                    $entry.Target.Basis += '; Ist-Zustand am System gelesen (secedit, auditpol, Registry, Dienste)'
                } else {
                    Write-Warning "The state of '$($entry.Target.Name)' could not be read from the system: $($state.Error)"
                    $entry.Target.Basis += '; Ist-Zustand am System konnte nicht gelesen werden'
                }
                $rows = @(Add-GPOBenchmarkSystemResult -Result $rows -State $state -Rule $Rule -Deviation $Deviation -TargetName $entry.Target.Name)
            }
            $rows
        })
    [pscustomobject]@{
        Result = $result
        Score  = @(Get-GPOBenchmarkScore -Result $result)
        Bsi    = @(if ('BSI' -in $Profile) { Get-GPOBsiStatus -Result $result -Requirement @(Get-GPOBsiRequirement) -Target @($targets | ForEach-Object { $_.Target }) })
        Target = @($targets | ForEach-Object { $_.Target })
        Policy = @($targets | ForEach-Object { $p = $_.Policy; foreach ($r in $p) { [pscustomobject]@{ Target = $_.Target.Name; Precedence = $r.Precedence; GpoName = $r.GpoName; State = $r.State; Reason = $r.Reason; LinkedAt = $r.LinkedAt } } })
    }
}

function Get-GPOBsiRequirement {
    <#
    .SYNOPSIS
        Reads the BSI IT-Grundschutz requirements of the module (SYS.1.2.3 Windows Server, APP.2.2 Active Directory Domain Services).
    .DESCRIPTION
        The requirement ids and levels (B basis, S standard, H increased protection) come from the IT-Grundschutz-Kompendium. Mode
        Checked means the status follows from the GPO checks, Partial that the checks give evidence and the rest is manual, Manual
        that a GPO cannot show it (process, concept, AD data).
    .OUTPUTS
        System.Management.Automation.PSCustomObject
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param()

    $file = Join-Path $script:BenchmarkFolder 'BSI.requirements.json'
    if (-not (Test-Path -LiteralPath $file)) { return }
    $document = Get-Content -LiteralPath $file -Raw -Encoding UTF8 | ConvertFrom-Json
    foreach ($entry in @(Get-GPOBenchmarkJsonValue $document 'Requirements' @())) {
        [pscustomobject]@{
            Id = [string]$entry.Id; Block = [string]$entry.Block; Level = [string]$entry.Level; Mode = [string]$entry.Mode
            Roles = @(Get-GPOBenchmarkJsonValue $entry 'Roles' $script:BenchmarkRole); Title = [string]$entry.Title; Hint = [string](Get-GPOBenchmarkJsonValue $entry 'Hint' '')
            TitleEn = [string](Get-GPOBenchmarkJsonValue $entry 'TitleEn' ''); HintEn = [string](Get-GPOBenchmarkJsonValue $entry 'HintEn' '')
        }
    }
}

function Get-GPOBsiBlock {
    <#
    .SYNOPSIS
        Reads the IT-Grundschutz building blocks (Bausteine) that the BSI requirements belong to.
    .DESCRIPTION
        Returns Id (for example SYS.1.2.3), Name, Layer and a short description, used to explain the requirement ids in the report.
    .OUTPUTS
        System.Management.Automation.PSCustomObject
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param()

    $file = Join-Path $script:BenchmarkFolder 'BSI.requirements.json'
    if (-not (Test-Path -LiteralPath $file)) { return }
    $document = Get-Content -LiteralPath $file -Raw -Encoding UTF8 | ConvertFrom-Json
    foreach ($entry in @(Get-GPOBenchmarkJsonValue $document 'Blocks' @())) {
        [pscustomobject]@{
            Id = [string]$entry.Id; Name = [string]$entry.Name; Layer = [string](Get-GPOBenchmarkJsonValue $entry 'Layer' '')
            Description = [string](Get-GPOBenchmarkJsonValue $entry 'Description' '')
            LayerEn = [string](Get-GPOBenchmarkJsonValue $entry 'LayerEn' ''); DescriptionEn = [string](Get-GPOBenchmarkJsonValue $entry 'DescriptionEn' '')
        }
    }
}

function Get-GPOBsiStatus {
    <#
    .SYNOPSIS
        Rates the BSI requirements per target from the results of the profile BSI.
    .DESCRIPTION
        One row per target and requirement. Status: Met (Checked requirement, all checks met), TechnicallyMet (Partial requirement, all
        checks met, the rest has to be shown otherwise), Deviation (a check failed), NotConfigured (no GPO sets a checked value)
        and Manual (cannot be rated from GPOs). Requirements that are not tested for the role of a target are left out.
    .PARAMETER Result
        Rows of Invoke-GPOBenchmarkTarget.
    .PARAMETER Requirement
        Output of Get-GPOBsiRequirement.
    .PARAMETER Target
        Targets (Name, Kind, Role).
    .OUTPUTS
        System.Management.Automation.PSCustomObject
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Result,
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Requirement,
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Target
    )

    foreach ($entry in $Target) {
        $rows = @($Result | Where-Object { $_.Target -eq $entry.Name -and $_.Profile -eq 'BSI' })
        foreach ($item in $Requirement) {
            if ($entry.Role -notin $item.Roles) { continue }
            $own = @($rows | Where-Object { $_.Reference -eq $item.Id })
            if ($own.Count -eq 0 -and $item.Mode -ne 'Manual') { continue }
            $fail = @($own | Where-Object Status -eq 'Fail').Count
            $notConfigured = @($own | Where-Object Status -eq 'NotConfigured').Count
            $status = if ($own.Count -eq 0) { 'Manual' }
            elseif ($fail -gt 0) { 'Deviation' }
            elseif ($notConfigured -gt 0) { 'NotConfigured' }
            elseif ($item.Mode -eq 'Partial') { 'TechnicallyMet' }
            else { 'Met' }
            [pscustomobject]@{
                Target = $entry.Name; TargetType = $entry.Kind; Role = $entry.Role; Requirement = $item.Id; Block = $item.Block
                Level = $item.Level; Title = $item.Title; Mode = $item.Mode; Status = $status; Checks = $own.Count
                Pass = @($own | Where-Object { $_.Status -in 'Pass', 'Accepted' }).Count; Fail = $fail; NotConfigured = $notConfigured; Hint = $item.Hint
                TitleEn = $(if ($item.PSObject.Properties['TitleEn']) { [string]$item.TitleEn } else { '' }); HintEn = $(if ($item.PSObject.Properties['HintEn']) { [string]$item.HintEn } else { '' })
            }
        }
    }
}

$script:BenchmarkCss = @'
:root{--ink:#1f2933;--muted:#697586;--line:#dde3ea;--bg:#f4f6f9;--card:#fff;--ok:#2e7d32;--warn:#e69500;--bad:#c62828;--acc:#1565c0;--grey:#9aa5b1}
*{box-sizing:border-box}
body{font-family:'Segoe UI',Arial,sans-serif;margin:0;background:var(--bg);color:var(--ink);line-height:1.45}
.wrap{max-width:1300px;margin:0 auto;padding:0 24px 56px}
.hero{background:linear-gradient(135deg,#0b3d6e,#1565c0);color:#fff;padding:26px 0 22px;margin-bottom:22px}
.hero .wrap{padding-bottom:0}
.hero h1{margin:0 0 6px;font-size:28px;border:0;color:#fff}
.hero .meta{opacity:.9;font-size:14px}
h2{margin:34px 0 12px;font-size:20px;border-bottom:2px solid var(--line);padding-bottom:6px}
h4{margin:18px 0 6px;font-size:15px;color:var(--acc)}
.notice{background:#fff8e1;border-left:4px solid var(--warn);padding:10px 14px;border-radius:4px;font-size:14px;margin:12px 0}
.cards{display:grid;grid-template-columns:repeat(auto-fill,minmax(340px,1fr));gap:16px}
.card{background:var(--card);border:1px solid var(--line);border-radius:10px;padding:16px;box-shadow:0 1px 2px rgba(0,0,0,.05)}
.card h3{margin:0 0 2px;font-size:16px;border:0}
.card .sub{color:var(--muted);font-size:13px;margin-bottom:12px}
.score{display:flex;gap:16px;align-items:center;margin-bottom:12px}
.ring{--p:0;--c:var(--grey);width:98px;height:98px;border-radius:50%;background:conic-gradient(var(--c) calc(var(--p) * 1%),#e6eaf0 0);display:grid;place-items:center;flex:none;-webkit-print-color-adjust:exact;print-color-adjust:exact}
.ring span{background:var(--card);width:74px;height:74px;border-radius:50%;display:grid;place-items:center;font-weight:700;font-size:21px}
.grade{display:inline-block;min-width:1.9em;text-align:center;color:#fff;font-weight:700;border-radius:6px;padding:1px 8px}
.gA{background:#2e7d32}.gB{background:#689f38}.gC{background:#f9a825;color:#1f2933}.gD{background:#ef6c00}.gE{background:#c62828}.gX{background:#9aa5b1}
.bar{display:flex;height:10px;border-radius:5px;overflow:hidden;background:#e6eaf0}
.bar i{display:block;height:100%;transition:width .25s}
.bar .p{background:var(--ok)}.bar .a{background:var(--acc)}.bar .n{background:var(--grey)}.bar .f{background:var(--bad)}
.legend{font-size:12.5px;color:var(--muted);margin-top:8px}
.legend b{color:var(--ink)}
table{border-collapse:collapse;width:100%;background:#fff;font-size:13.5px}
th{background:#eef2f7;text-align:left;padding:7px 10px;border-bottom:2px solid var(--line);position:sticky;top:var(--tb,0px)}
td{padding:6px 10px;border-bottom:1px solid var(--line);vertical-align:top;overflow-wrap:anywhere}
tr:hover td:not(.cell){background:#f8fafc}
.matrix td.cell{text-align:center;font-weight:700;color:#fff;min-width:110px}
.matrix td.cell.gC{color:#1f2933}
.st{display:inline-block;padding:1px 9px;border-radius:10px;font-size:12px;font-weight:600;white-space:nowrap}
.st-Pass{background:#e3f4e4;color:#1b5e20}.st-Fail{background:#fde7e9;color:#b71c1c}.st-NotConfigured{background:#eceff3;color:#44505c}.st-Accepted{background:#e3eefb;color:#0d47a1}
.st-Met{background:#e3f4e4;color:#1b5e20}.st-TechnicallyMet{background:#eaf5d9;color:#33691e}.st-Deviation{background:#fde7e9;color:#b71c1c}.st-Manual{background:#fff4d6;color:#7a5200}
.lvl{display:inline-block;min-width:1.6em;text-align:center;border-radius:4px;padding:0 6px;font-size:12px;font-weight:700;background:#eef2f7}
.sev-High{color:#c62828;font-weight:700}.sev-Medium{color:#b26a00;font-weight:600}.sev-Low{color:#697586}
.catrow{display:grid;grid-template-columns:minmax(150px,260px) 1fr 120px;gap:12px;align-items:center;margin:5px 0;font-size:13.5px}
details{background:#fff;border:1px solid var(--line);border-radius:8px;margin:10px 0;padding:4px 14px 10px}
details details{border:0;border-top:1px dashed var(--line);border-radius:0;margin:12px 0 0;padding:6px 0 0}
summary{cursor:pointer;font-weight:600;padding:7px 0}
.muted{color:var(--muted)}
.small{font-size:12.5px}
code{background:#eef2f7;padding:1px 5px;border-radius:4px;font-family:Consolas,monospace;font-size:12.5px}
.tag{display:inline-block;background:#eef2f7;border-radius:4px;padding:0 6px;font-size:12px;margin-left:4px}
.cond{color:#b26a00;font-weight:600}
.cons-Confirmed{color:#1b5e20}.cons-Drift{color:#b71c1c;font-weight:600}.cons-SystemBetter{color:#0d47a1}.cons-Gap{color:#44505c}
.toolbar{position:sticky;top:0;z-index:10;background:var(--bg);padding:8px 0;margin:0 0 14px;display:flex;flex-wrap:wrap;gap:6px 14px;align-items:center;border-bottom:1px solid var(--line);box-shadow:0 4px 8px -6px rgba(0,0,0,.25)}
.toolbar input{padding:6px 14px;min-width:240px;border:1px solid var(--line);border-radius:18px;font:inherit}
.fchips{display:inline-flex;flex-wrap:wrap;gap:6px;align-items:center}
.fchips .lbl{color:var(--muted);font-size:12.5px;margin-right:2px}
.chip{border:1px solid var(--line);background:#fff;border-radius:14px;padding:3px 12px;font:inherit;font-size:13px;cursor:pointer;color:var(--ink)}
.chip:hover{background:#eef2f7}
.chip.on{background:var(--acc);border-color:var(--acc);color:#fff}
@media print{.toolbar{display:none}}
@media (max-height:520px){.toolbar{position:static}}
@media print{body{background:#fff}.hero{-webkit-print-color-adjust:exact;print-color-adjust:exact}details{break-inside:avoid}th{position:static}}
'@

function Format-GPOBenchmarkScore {
    [CmdletBinding()]
    [OutputType([string])]
    param([AllowNull()]$Value, [switch]$Invariant)

    if ($null -eq $Value) { return '-' }
    $culture = if ($Invariant) { [cultureinfo]::InvariantCulture } else { [cultureinfo]::CurrentCulture }
    ([double]$Value).ToString('0.0', $culture)
}

function Get-GPOBenchmarkText {
    <#
    .SYNOPSIS
        Returns the texts of the benchmark report in German (de) or English (en).
    .DESCRIPTION
        Values contain HTML entities and are inserted into the page unescaped. {0}, {1} and {2} are placeholders for -f.
    .PARAMETER Language
        de (default) or en.
    .OUTPUTS
        System.Collections.Hashtable
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param([ValidateSet('de', 'en')][string]$Language = 'de')

    $de = @{
        HtmlLang = 'de'; Created = 'Erstellt: '; Customer = 'Kunde: '
        NoticeIntro = '<b>Hinweis:</b> Diese Auswertung pr&uuml;ft, was die auf das System wirkenden Gruppenrichtlinien konfigurieren. Sie ist eine technische Vorpr&uuml;fung und kein zertifiziertes Audit (zum Beispiel CIS-CAT oder DISA-STIG-Pr&uuml;fung). &bdquo;Nicht konfiguriert&ldquo; hei&szlig;t nur, dass keine GPO den Wert setzt: der Betriebssystem-Standard oder eine lokale Einstellung kann trotzdem sicher sein. '
        NoticeSystem = 'Zus&auml;tzlich wurde der Ist-Zustand der Computer am System gelesen (secedit, auditpol, Registry, Dienste): die Spalte &bdquo;Am System&ldquo; zeigt ihn und ob die GPO dort wirkt.'
        NoticeNoSystem = 'Den tats&auml;chlichen Ist-Zustand eines Systems zeigt diese Pr&uuml;fung nicht.'
        StatusPass = 'Erf&uuml;llt'; StatusFail = 'Abweichung'; StatusNotConfigured = 'Nicht konfiguriert'; StatusAccepted = 'Begr&uuml;ndete Abweichung'
        SevHigh = 'Hoch'; SevMedium = 'Mittel'; SevLow = 'Niedrig'
        ConsConfirmed = 'am System best&auml;tigt'; ConsDrift = 'GPO wirkt am System nicht'; ConsSystemBetter = 'System besser als die GPO'; ConsGap = 'L&uuml;cke best&auml;tigt'
        ColGreen = 'gr&uuml;n'; ColRed = 'rot'; ColGrey = 'grau'; ColBlue = 'blau'
        LegendPass = 'Eine wirksame GPO setzt den Wert wie gefordert.'
        LegendFail = 'Eine wirksame GPO setzt einen anderen Wert als gefordert. Hier besteht Handlungsbedarf, die Spalte &bdquo;Empfehlung&ldquo; nennt die Korrektur.'
        LegendNotConfigured = 'Keine wirksame GPO setzt den Wert. Es gilt dann der Betriebssystem-Standard oder eine lokale Einstellung. Im Score z&auml;hlt das als nicht erf&uuml;llt.'
        LegendAccepted = 'Die Pr&uuml;fung ist nicht erf&uuml;llt (Abweichung oder nicht konfiguriert), die Abweichung ist aber <b>bewusst gewollt</b> und im <b>Abweichungsregister</b> dokumentiert (CSV-Datei, die beim Lauf mit <code>-DeviationFile</code> angegeben wird), mit Begr&uuml;ndung, Freigabe und optionalem Ablaufdatum, zum Beispiel weil eine Anwendung den Sollwert nicht verkraftet. Im Score z&auml;hlt sie als erf&uuml;llt. Der Bericht zeigt Begr&uuml;ndung und in Klammern die freigebende Person. Ein abgelaufener Eintrag z&auml;hlt nicht mehr.<br><b>Wo hinterlegen?</b> In einer CSV-Datei (Abweichungsregister) mit den Spalten <code>RuleId;Reason;Target;Profile;ApprovedBy;ExpiresOn</code>. Die <code>RuleId</code> steht im Bericht unter dem Titel der Pr&uuml;fung, <code>Reason</code> ist die Begr&uuml;ndung, <code>Target</code> und <code>Profile</code> grenzen ein (leer oder * = alle), <code>ApprovedBy</code> und <code>ExpiresOn</code> sind optional. Die Datei geben Sie beim Lauf an: <code>New-GPODocumentation -Benchmark -DeviationFile .\abweichungen.csv</code> oder <code>Invoke-GPOSecurityBenchmark -RunPath ... -DeviationFile .\abweichungen.csv</code> (Stapelbetrieb: <code>deviationFile</code>). Vorlage: <code>Examples\benchmark-deviations.sample.csv</code>.'
        LegendSystem = 'Der Wert, den das System selbst hat (gelesen mit secedit, auditpol, Registry und Dienste-Abfrage), gepr&uuml;ft gegen denselben Sollwert. <b>am System best&auml;tigt</b>: GPO und System erf&uuml;llen die Pr&uuml;fung. <b>GPO wirkt am System nicht</b>: die GPO erf&uuml;llt sie, das System nicht (zum Beispiel GPO nicht angewendet, noch nicht aktualisiert oder lokal &uuml;berschrieben). <b>System besser als die GPO</b>: das System erf&uuml;llt sie, die GPO nicht (Standardwert oder lokale Einstellung). <b>L&uuml;cke best&auml;tigt</b>: beide erf&uuml;llen sie nicht. Domain Controller zeigen die Kontorichtlinie der Dom&auml;ne, Member Server ihre lokale.'
        LegendSummary = 'So lesen Sie diesen Bericht: Status und Farben'
        ColStatus = 'Status'; ColBarColor = 'Balkenfarbe'; ColMeaning = 'Bedeutung'
        LegendNote = 'Kritikalit&auml;t: Hoch z&auml;hlt dreifach, Mittel zweifach, Niedrig einfach im Score. &bdquo;Bedingt&ldquo; hei&szlig;t: die wirksame GPO hat einen Filter (Sicherheitsfilterung oder WMI-Filter), ob sie wirkt, h&auml;ngt vom einzelnen System ab.'
        LegendNoAccepted = ' <b>In diesem Bericht ist keine begr&uuml;ndete Abweichung hinterlegt</b> (kein Abweichungsregister angegeben oder alle Eintr&auml;ge abgelaufen), deshalb bleibt dieser Status leer.'
        H2Overview = 'Ergebnis auf einen Blick'; ColSystem = 'System'; ColRole = 'Rolle'
        ScoreNote = 'Score = gewichteter Anteil erf&uuml;llter (und begr&uuml;ndet akzeptierter) Pr&uuml;fungen an allen Pr&uuml;fungen; nicht konfigurierte z&auml;hlen als nicht erf&uuml;llt. Note: A ab 90, B ab 75, C ab 60, D ab 40, sonst E.'
        H2Cards = 'Bewertung je System und Profil'; OnlyConfigured = 'Nur Konfiguriertes: '; ChecksSuffix = ' Pr&uuml;fungen'
        CardPass = 'erf&uuml;llt'; CardFail = 'Abweichung'; CardNotConfigured = 'nicht konfiguriert'; CardAccepted = 'begr&uuml;ndete Abweichung'
        CardConditional = '{0} bedingt (GPO mit Filter)'; SystemRead = 'Am System gelesen: '; Drift = '<b>{0}</b> GPO-Einstellungen wirken am System nicht'
        SystemNotRead = 'Der Ist-Zustand am System konnte nicht gelesen werden (siehe Spalte &bdquo;Am System&ldquo;).'
        SearchPlaceholder = 'Pr&uuml;fung, Kategorie, GPO, Wert ...'; Profile = 'Profil'; System = 'System'; ScopeTitle = 'Status-Zahlen und Tabellen beziehen sich nur auf die Auswahl'
        All = 'Alle'; StatusLabel = 'Status:'; SeverityLabel = 'Kritikalit&auml;t:'
        TitleFail = 'Eine wirksame GPO setzt einen anderen Wert als gefordert'; TitleNotConfigured = 'Keine wirksame GPO setzt den Wert'
        TitleAccepted = 'Nicht erf&uuml;llt, aber bewusst gewollt und im Abweichungsregister dokumentiert (-DeviationFile); z&auml;hlt als erf&uuml;llt'
        TitlePass = 'Eine wirksame GPO setzt den Wert wie gefordert'
        JsOf = ' von '; JsShown = 'angezeigt'; JsChecksShown = ' Pr\u00fcfungen angezeigt'
        H2Details = 'Details'; H3Categories = 'Kategorien'
        ColCheck = 'Pr&uuml;fung'; ColCategory = 'Kategorie'; ColSeverity = 'Kritikalit&auml;t'; ColExpected = 'Soll'; ColActual = 'Ist'
        ColSystemValue = 'Am System'; ColGpo = 'Wirksame GPO'; ColRecommendation = 'Empfehlung'
        Overridden = '&uuml;berstimmt: '; CondGpo = 'bedingt: GPO mit Filter'; Justification = 'Begr&uuml;ndung: '
        H3Open = 'Abweichungen und nicht konfigurierte Einstellungen ('; NoDeviations = 'Keine Abweichungen.'; NoneText = 'Keine.'
        DoneSummary = 'Erf&uuml;llte und begr&uuml;ndet akzeptierte Pr&uuml;fungen ('
        RemediationPrefix = 'Sollwert setzen: '; BasisMap = @()
        H2Bsi = 'BSI IT-Grundschutz: Anforderungen'
        BsiIntro = '<p class="muted small">Die Kennungen folgen dem IT-Grundschutz-Kompendium des BSI: <b>SYS</b> und <b>APP</b> sind die Schichten (IT-Systeme, Anwendungen), die Zahlen benennen den Baustein, <b>A</b> mit Nummer ist eine Anforderung des Bausteins (zum Beispiel SYS.1.2.3.A3 = Anforderung 3 des Bausteins SYS.1.2.3). Die Anforderungen sind zum gro&szlig;en Teil konzept- und prozessbezogen. Bewertet wird nur der Teil, den eine Gruppenrichtlinie zeigt. &bdquo;Technisch erf&uuml;llt&ldquo; hei&szlig;t: die gepr&uuml;ften GPO-Einstellungen stimmen, der Rest ist anderweitig nachzuweisen. &bdquo;Manuell nachzuweisen&ldquo; ist keine Abweichung, sondern nicht aus GPOs bewertbar. Stufen: Basis = MUSS, Standard = SOLLTE, Erh&ouml;ht = bei erh&ouml;htem Schutzbedarf.</p>'
        ColBlock = 'Baustein'; ColBlockName = 'Name'; ColLayer = 'Schicht'; ColSubject = 'Gegenstand'
        BsiTargetSummary = ' &ndash; {0} von {1} Anforderungen aus GPOs bewertbar, {2} davon technisch erf&uuml;llt'
        H4Block = 'Baustein '; ColRequirement = 'Anforderung'; ColLevel = 'Stufe'; ColChecksMet = 'Pr&uuml;fungen erf&uuml;llt'; ColHint = 'Hinweis'; BsiOf = '{0} von {1}'
        BsiMet = 'Erf&uuml;llt'; BsiTechnicallyMet = 'Technisch erf&uuml;llt'; BsiDeviation = 'Abweichung'; BsiNotConfigured = 'Nicht konfiguriert'; BsiManual = 'Manuell nachzuweisen'
        LevelB = 'Basis'; LevelS = 'Standard'; LevelH = 'Erh&ouml;ht'
        H2Method = 'Methodik und Grenzen'; MethodBasis = 'Grundlage:'
        MethodEffective = '<li><b>Wirksame Richtlinie:</b> Je System werden die GPOs nach Rangfolge ausgewertet; die erste GPO, die eine Einstellung setzt, gewinnt. Bei Computern flie&szlig;en Sicherheitsfilterung, deaktivierte Computerkonfiguration und (optional) WMI-Filter ein, bei OUs gelten gefilterte GPOs als bedingt. Site-Links werden nicht ber&uuml;cksichtigt.</li>'
        MethodAccount = '<li><b>Kontorichtlinien</b> von Domain Controllern z&auml;hlen nur aus GPOs, die an der Dom&auml;ne verkn&uuml;pft sind.</li>'
        MethodWeight = '<li><b>Gewichtung:</b> Hoch = 3, Mittel = 2, Niedrig = 1. Der Score z&auml;hlt nicht konfigurierte Pr&uuml;fungen als nicht erf&uuml;llt; &bdquo;Nur Konfiguriertes&ldquo; l&auml;sst sie weg.</li>'
        MethodAccepted = '<li><b>Begr&uuml;ndete Abweichungen</b> (Abweichungsregister) z&auml;hlen als erf&uuml;llt und stehen mit Begr&uuml;ndung im Bericht.</li>'
        MethodSystem = '<li><b>Am System gelesen:</b> Kontorichtlinie, Benutzerrechte und Kerberos-Richtlinie mit <code>secedit</code>, die erweiterte &Uuml;berwachungsrichtlinie mit <code>auditpol</code> (&uuml;ber die GUID der Unterkategorie, unabh&auml;ngig von der Anzeigesprache), Registry-Werte und Dienste direkt. Das ist eine Momentaufnahme des gelesenen Systems; eine nicht gelesene Zeile bleibt beim GPO-Ergebnis.</li>'
        MethodCsv = '<li>Alle Ergebnisse stehen zus&auml;tzlich als CSV f&uuml;r Excel und Pivot-Tabellen bereit (BenchmarkResults.csv, BenchmarkScores.csv).</li>'
    }
    if ($Language -eq 'de') { return $de }

    $en = $de.Clone()
    $translation = @{
        HtmlLang = 'en'; Created = 'Created: '; Customer = 'Customer: '
        NoticeIntro = '<b>Note:</b> This assessment checks what the Group Policies that apply to the system configure. It is a technical pre-check and not a certified audit (for example CIS-CAT or a DISA STIG check). &ldquo;Not configured&rdquo; only means that no GPO sets the value: the operating system default or a local setting can still be secure. '
        NoticeSystem = 'In addition, the actual state of the computers was read from the system (secedit, auditpol, registry, services): the column &ldquo;On the system&rdquo; shows it and whether the GPO takes effect there.'
        NoticeNoSystem = 'This check does not show the actual state of a system.'
        StatusPass = 'Met'; StatusFail = 'Deviation'; StatusNotConfigured = 'Not configured'; StatusAccepted = 'Justified deviation'
        SevHigh = 'High'; SevMedium = 'Medium'; SevLow = 'Low'
        ConsConfirmed = 'confirmed on the system'; ConsDrift = 'GPO has no effect on the system'; ConsSystemBetter = 'system better than the GPO'; ConsGap = 'gap confirmed'
        ColGreen = 'green'; ColRed = 'red'; ColGrey = 'grey'; ColBlue = 'blue'
        LegendPass = 'An effective GPO sets the value as required.'
        LegendFail = 'An effective GPO sets a different value than required. Action is needed; the column &ldquo;Recommendation&rdquo; names the correction.'
        LegendNotConfigured = 'No effective GPO sets the value. The operating system default or a local setting applies then. In the score this counts as not met.'
        LegendAccepted = 'The check is not met (deviation or not configured), but the deviation is <b>intended</b> and documented in the <b>deviation register</b> (a CSV file that is given with <code>-DeviationFile</code> when the run starts), with justification, approval and an optional expiry date, for example because an application cannot tolerate the desired value. In the score it counts as met. The report shows the justification and, in brackets, the approving person. An expired entry no longer counts.<br><b>Where to store it?</b> In a CSV file (deviation register) with the columns <code>RuleId;Reason;Target;Profile;ApprovedBy;ExpiresOn</code>. The <code>RuleId</code> is shown in the report below the title of the check, <code>Reason</code> is the justification, <code>Target</code> and <code>Profile</code> narrow it down (empty or * = all), <code>ApprovedBy</code> and <code>ExpiresOn</code> are optional. You give the file when you run: <code>New-GPODocumentation -Benchmark -DeviationFile .\deviations.csv</code> or <code>Invoke-GPOSecurityBenchmark -RunPath ... -DeviationFile .\deviations.csv</code> (batch mode: <code>deviationFile</code>). Template: <code>Examples\benchmark-deviations.sample.csv</code>.'
        LegendSystem = 'The value the system itself has (read with secedit, auditpol, registry and service queries), checked against the same desired value. <b>confirmed on the system</b>: GPO and system meet the check. <b>GPO has no effect on the system</b>: the GPO meets it, the system does not (for example GPO not applied, not yet refreshed or overridden locally). <b>system better than the GPO</b>: the system meets it, the GPO does not (default value or local setting). <b>gap confirmed</b>: neither meets it. Domain controllers show the account policy of the domain, member servers their local one.'
        LegendSummary = 'How to read this report: status and colors'
        ColStatus = 'Status'; ColBarColor = 'Bar color'; ColMeaning = 'Meaning'
        LegendNote = 'Severity: High counts three times, Medium twice, Low once in the score. &ldquo;Conditional&rdquo; means: the effective GPO has a filter (security filtering or WMI filter); whether it applies depends on the individual system.'
        LegendNoAccepted = ' <b>This report contains no justified deviation</b> (no deviation register given or all entries expired), so this status stays empty.'
        H2Overview = 'Result at a glance'; ColSystem = 'System'; ColRole = 'Role'
        ScoreNote = 'Score = weighted share of met (and justifiably accepted) checks among all checks; not configured counts as not met. Grade: A from 90, B from 75, C from 60, D from 40, otherwise E.'
        H2Cards = 'Rating per system and profile'; OnlyConfigured = 'Configured only: '; ChecksSuffix = ' checks'
        CardPass = 'met'; CardFail = 'deviation'; CardNotConfigured = 'not configured'; CardAccepted = 'justified deviation'
        CardConditional = '{0} conditional (GPO with filter)'; SystemRead = 'Read from the system: '; Drift = '<b>{0}</b> GPO settings have no effect on the system'
        SystemNotRead = 'The actual state could not be read from the system (see column &ldquo;On the system&rdquo;).'
        SearchPlaceholder = 'Check, category, GPO, value ...'; Profile = 'Profile'; System = 'System'; ScopeTitle = 'Status counts and tables refer to the selection only'
        All = 'All'; StatusLabel = 'Status:'; SeverityLabel = 'Severity:'
        TitleFail = 'An effective GPO sets a different value than required'; TitleNotConfigured = 'No effective GPO sets the value'
        TitleAccepted = 'Not met, but intended and documented in the deviation register (-DeviationFile); counts as met'
        TitlePass = 'An effective GPO sets the value as required'
        JsOf = ' of '; JsShown = 'shown'; JsChecksShown = ' checks shown'
        H2Details = 'Details'; H3Categories = 'Categories'
        ColCheck = 'Check'; ColCategory = 'Category'; ColSeverity = 'Severity'; ColExpected = 'Desired'; ColActual = 'Actual'
        ColSystemValue = 'On the system'; ColGpo = 'Effective GPO'; ColRecommendation = 'Recommendation'
        Overridden = 'overridden: '; CondGpo = 'conditional: GPO with filter'; Justification = 'Justification: '
        H3Open = 'Deviations and settings that are not configured ('; NoDeviations = 'No deviations.'; NoneText = 'None.'
        DoneSummary = 'Met and justifiably accepted checks ('
        RemediationPrefix = 'Set the desired value: '
        BasisMap = @(
            , @('Computer: Modell aus dem AD mit Sicherheitsfilterung und WMI-Filter', 'Computer: model from AD with security filtering and WMI filter')
            , @('Computer: Modell aus dem AD mit Sicherheitsfilterung (WMI-Filter nicht ausgewertet)', 'Computer: model from AD with security filtering (WMI filter not evaluated)')
            , @('OU: Modell aus den Verkn&uuml;pfungen (GPOs mit Sicherheits- oder WMI-Filter z&auml;hlen als bedingt)', 'OU: model from the links (GPOs with security or WMI filter count as conditional)')
            , @('; Ist-Zustand am System gelesen (secedit, auditpol, Registry, Dienste)', '; actual state read from the system (secedit, auditpol, registry, services)')
            , @('; Ist-Zustand am System konnte nicht gelesen werden', '; actual state could not be read from the system')
        )
        H2Bsi = 'BSI IT-Grundschutz: requirements'
        BsiIntro = '<p class="muted small">The identifiers follow the IT-Grundschutz Compendium of the BSI: <b>SYS</b> and <b>APP</b> are the layers (IT systems, applications), the numbers name the building block, <b>A</b> with a number is a requirement of the building block (for example SYS.1.2.3.A3 = requirement 3 of building block SYS.1.2.3). Most requirements relate to concepts and processes. Only the part that a Group Policy shows is rated. &ldquo;Technically met&rdquo; means: the checked GPO settings are correct, the rest has to be shown otherwise. &ldquo;To be shown manually&rdquo; is not a deviation but cannot be rated from GPOs. Levels: Basic = MUST, Standard = SHOULD, Elevated = for elevated protection needs.</p>'
        ColBlock = 'Building block'; ColBlockName = 'Name'; ColLayer = 'Layer'; ColSubject = 'Subject'
        BsiTargetSummary = ' &ndash; {0} of {1} requirements can be rated from GPOs, {2} of them technically met'
        H4Block = 'Building block '; ColRequirement = 'Requirement'; ColLevel = 'Level'; ColChecksMet = 'Checks met'; ColHint = 'Hint'; BsiOf = '{0} of {1}'
        BsiMet = 'Met'; BsiTechnicallyMet = 'Technically met'; BsiDeviation = 'Deviation'; BsiNotConfigured = 'Not configured'; BsiManual = 'To be shown manually'
        LevelB = 'Basic'; LevelS = 'Standard'; LevelH = 'Elevated'
        H2Method = 'Method and limits'; MethodBasis = 'Basis:'
        MethodEffective = '<li><b>Effective policy:</b> For each system the GPOs are evaluated by precedence; the first GPO that sets a setting wins. For computers, security filtering, a disabled computer configuration and (optionally) WMI filters are taken into account; for OUs, filtered GPOs count as conditional. Site links are not considered.</li>'
        MethodAccount = '<li><b>Account policies</b> of domain controllers count only from GPOs linked at the domain.</li>'
        MethodWeight = '<li><b>Weighting:</b> High = 3, Medium = 2, Low = 1. The score counts checks that are not configured as not met; &ldquo;Configured only&rdquo; leaves them out.</li>'
        MethodAccepted = '<li><b>Justified deviations</b> (deviation register) count as met and appear in the report with their justification.</li>'
        MethodSystem = '<li><b>Read from the system:</b> account policy, user rights and Kerberos policy with <code>secedit</code>, the advanced audit policy with <code>auditpol</code> (by the GUID of the subcategory, independent of the display language), registry values and services directly. This is a snapshot of the system that was read; a row that was not read keeps the GPO result.</li>'
        MethodCsv = '<li>All results are also available as CSV for Excel and pivot tables (BenchmarkResults.csv, BenchmarkScores.csv).</li>'
    }
    foreach ($key in $translation.Keys) { $en[$key] = $translation[$key] }
    $en
}

function New-GPOBenchmarkPage {
    <#
    .SYNOPSIS
        Renders the security benchmark report (own HTML and CSS) from the results and scores.
    .PARAMETER Result
        Rows of Invoke-GPOBenchmarkTarget.
    .PARAMETER Score
        Rows of Get-GPOBenchmarkScore.
    .PARAMETER Target
        Targets (Name, Kind, Role, Basis) in report order.
    .PARAMETER Info
        Hashtable with Domain, CustomerName, Generated, Version and Origin.
    .OUTPUTS
        System.String
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Result,
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Score,
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Target,
        [Parameter(Mandatory)][hashtable]$Info,
        [AllowEmptyCollection()][object[]]$Bsi = @()
    )

    $e = { param($t) ConvertTo-HtmlText $t }
    $language = if ($Info.ContainsKey('Language') -and $Info.Language) { [string]$Info.Language } else { 'de' }
    $tx = Get-GPOBenchmarkText -Language $language
    $statusLabel = @{ Pass = $tx.StatusPass; Fail = $tx.StatusFail; NotConfigured = $tx.StatusNotConfigured; Accepted = $tx.StatusAccepted }
    $severityLabel = @{ High = $tx.SevHigh; Medium = $tx.SevMedium; Low = $tx.SevLow }
    $roleLabel = @{ DomainController = 'Domain Controller'; MemberServer = 'Member Server' }
    $gradeClass = { param($g) if ($g -in 'A', 'B', 'C', 'D', 'E') { "g$g" } else { 'gX' } }
    $overall = @($Score | Where-Object { $_.Category -eq '(All)' })
    $profiles = @($overall | ForEach-Object { $_.Profile } | Select-Object -Unique)
    $hasSystem = @($Result | Where-Object { $_.PSObject.Properties['SystemStatus'] }).Count -gt 0
    $consistencyLabel = @{ Confirmed = $tx.ConsConfirmed; Drift = $tx.ConsDrift; SystemBetter = $tx.ConsSystemBetter; Gap = $tx.ConsGap }
    $sb = [System.Text.StringBuilder]::new()

    $title = 'Security Benchmark ' + [string]$Info.Domain
    [void]$sb.AppendLine('<div class="hero"><div class="wrap">')
    [void]$sb.AppendLine('<h1>' + (& $e $title) + '</h1>')
    $meta = @($tx.Created + (& $e $Info.Generated), 'GPODocumentation ' + (& $e $Info.Version))
    if ($Info.CustomerName) { $meta = @($tx.Customer + (& $e $Info.CustomerName)) + $meta }
    [void]$sb.AppendLine('<div class="meta">' + ($meta -join ' &middot; ') + '</div>')
    [void]$sb.AppendLine('</div></div><div class="wrap">')
    $toolbarAt = $sb.Length
    [void]$sb.AppendLine('<div class="notice">' + $tx.NoticeIntro +
        $(if ($hasSystem) { $tx.NoticeSystem } else { $tx.NoticeNoSystem }) + '</div>')

    # Legend: what the statuses and the bar colors mean
    $acceptedTotal = @($Result | Where-Object { $_.Status -eq 'Accepted' }).Count
    $legendRows = @(
        , @(('<span class="st st-Pass">' + $tx.StatusPass + '</span>'), $tx.ColGreen, $tx.LegendPass)
        , @(('<span class="st st-Fail">' + $tx.StatusFail + '</span>'), $tx.ColRed, $tx.LegendFail)
        , @(('<span class="st st-NotConfigured">' + $tx.StatusNotConfigured + '</span>'), $tx.ColGrey, $tx.LegendNotConfigured)
        , @(('<span class="st st-Accepted">' + $tx.StatusAccepted + '</span>'), $tx.ColBlue, $tx.LegendAccepted)
    )
    if ($hasSystem) {
        $legendRows += , @(('<b>' + $tx.ColSystemValue + '</b>'), '-', $tx.LegendSystem)
    }
    [void]$sb.AppendLine('<details><summary>' + $tx.LegendSummary + '</summary>')
    [void]$sb.AppendLine((ConvertTo-HtmlTable -Header $tx.ColStatus, $tx.ColBarColor, $tx.ColMeaning -Row $legendRows -ColumnWidth '20%', '10%', '70%'))
    $legendNote = '<p class="small muted">' + $tx.LegendNote
    if ($acceptedTotal -eq 0) { $legendNote += $tx.LegendNoAccepted }
    [void]$sb.AppendLine($legendNote + '</p></details>')

    # Overview matrix
    [void]$sb.AppendLine('<h2>' + $tx.H2Overview + '</h2>')
    $head = '<tr><th>' + $tx.ColSystem + '</th><th>' + $tx.ColRole + '</th>' + (($profiles | ForEach-Object { '<th style="text-align:center">' + (& $e $_) + '</th>' }) -join '') + '</tr>'
    [void]$sb.AppendLine('<table class="matrix">' + $head)
    foreach ($t in $Target) {
        $cells = foreach ($p in $profiles) {
            $s = $overall | Where-Object { $_.Target -eq $t.Name -and $_.Profile -eq $p } | Select-Object -First 1
            if ($s) { '<td class="cell {0}">{1} % &nbsp;{2}</td>' -f (& $gradeClass $s.Grade), (Format-GPOBenchmarkScore $s.Score), $s.Grade } else { '<td class="muted" style="text-align:center">-</td>' }
        }
        [void]$sb.AppendLine('<tr><td><b>' + (& $e $t.Name) + '</b> <span class="tag">' + (& $e $t.Kind) + '</span></td><td>' + $roleLabel[$t.Role] + '</td>' + ($cells -join '') + '</tr>')
    }
    [void]$sb.AppendLine('</table>')
    [void]$sb.AppendLine('<p class="muted small">' + $tx.ScoreNote + '</p>')

    # Scorecards
    [void]$sb.AppendLine('<h2>' + $tx.H2Cards + '</h2><div class="cards">')
    foreach ($t in $Target) {
        foreach ($p in $profiles) {
            $s = $overall | Where-Object { $_.Target -eq $t.Name -and $_.Profile -eq $p } | Select-Object -First 1
            if (-not $s) { continue }
            $n = [math]::Max(1, [int]$s.Checks)
            $pct = { param($c) [string]::Format([cultureinfo]::InvariantCulture, '{0:0.##}', (100.0 * $c / $n)) }
            $conditional = @($Result | Where-Object { $_.Target -eq $t.Name -and $_.Profile -eq $p -and $_.Conditional }).Count
            $ringValue = if ($null -ne $s.Score) { Format-GPOBenchmarkScore $s.Score -Invariant } else { '0' }
            [void]$sb.AppendLine('<div class="card"><h3>' + (& $e $t.Name) + ' &ndash; ' + (& $e $p) + '</h3>')
            $basis = [string]$t.Basis
            foreach ($pair in $tx.BasisMap) { $basis = $basis.Replace($pair[0], $pair[1]) }
            [void]$sb.AppendLine('<div class="sub">' + $roleLabel[$t.Role] + ' &middot; ' + $basis + '</div>')
            [void]$sb.AppendLine('<div class="score"><div class="ring" style="--p:' + $ringValue + ';--c:' +
                $(switch ($s.Grade) { 'A' { '#2e7d32' } 'B' { '#689f38' } 'C' { '#f9a825' } 'D' { '#ef6c00' } 'E' { '#c62828' } default { '#9aa5b1' } }) + '"><span>' +
                (Format-GPOBenchmarkScore $s.Score) + '</span></div><div><span class="grade ' + (& $gradeClass $s.Grade) + '">' + $s.Grade + '</span>' +
                '<div class="small muted" style="margin-top:6px">' + $tx.OnlyConfigured + '<b>' + (Format-GPOBenchmarkScore $s.ScoreConfigured) + ' %</b><br>' + $s.Checks + $tx.ChecksSuffix + '</div></div></div>')
            [void]$sb.AppendLine('<div class="bar"><i class="p" style="width:' + (& $pct $s.Pass) + '%"></i><i class="a" style="width:' + (& $pct $s.Accepted) + '%"></i><i class="n" style="width:' + (& $pct $s.NotConfigured) + '%"></i><i class="f" style="width:' + (& $pct $s.Fail) + '%"></i></div>')
            $legend = '<b>' + $s.Pass + '</b> ' + $tx.CardPass + ' &middot; <b>' + $s.Fail + '</b> ' + $tx.CardFail + ' &middot; <b>' + $s.NotConfigured + '</b> ' + $tx.CardNotConfigured + ' &middot; <b>' + $s.Accepted + '</b> ' + $tx.CardAccepted
            if ($conditional -gt 0) { $legend += ' &middot; <span class="cond">' + ($tx.CardConditional -f $conditional) + '</span>' }
            $systemLine = ''
            if ($s.PSObject.Properties['SystemScore']) {
                $systemLine = '<div class="legend">' + $tx.SystemRead + '<b>' + (Format-GPOBenchmarkScore $s.SystemScore) + ' %</b> <span class="grade ' + (& $gradeClass $s.SystemGrade) + '">' + $s.SystemGrade + '</span>' +
                $(if ([int]$s.Drift -gt 0) { ' &middot; <span class="cond">' + ($tx.Drift -f $s.Drift) + '</span>' } else { '' }) + '</div>'
            } elseif ($hasSystem -and $t.Kind -eq 'Computer') {
                $systemLine = '<div class="legend cond">' + $tx.SystemNotRead + '</div>'
            }
            [void]$sb.AppendLine('<div class="legend">' + $legend + '</div>' + $systemLine + '</div>')
        }
    }
    [void]$sb.AppendLine('</div>')

    # Search and filter (status and severity) over all check tables; built here, placed at the top of the page so that it is pinned from the start
    $toolbarFrom = $sb.Length
    # Profile and system chips (only with more than one): the status counts below follow them, so they never mix profiles
    $scopeChips = ''
    foreach ($g in @((, @('pr', $tx.Profile, @($profiles))), (, @('tg', $tx.System, @($Target | ForEach-Object { $_.Name }))))) {
        $key, $caption, $values = $g[0]
        if (@($values).Count -lt 2) { continue }
        $scopeChips += '<span class="fchips"><span class="lbl" title="' + $tx.ScopeTitle + '">' + $caption + ':</span>' +
            '<button class="chip on" data-g="' + $key + '" onclick="bSet(''' + $key + ''',''all'',this)">' + $tx.All + '</button>' +
            ((@($values) | ForEach-Object { '<button class="chip" data-g="' + $key + '" data-v="' + (& $e $_) + '" onclick="bSet(''' + $key + ''',this.getAttribute(''data-v''),this)">' + (& $e $_) + '</button>' }) -join '') + '</span>'
    }
    [void]$sb.AppendLine('<div class="toolbar"><input type="search" id="bq" placeholder="' + $tx.SearchPlaceholder + '" oninput="bSet(''q'',this.value)">' + $scopeChips +
        '<span class="fchips"><span class="lbl">' + $tx.StatusLabel + '</span>' +
        '<button class="chip on" data-g="st" onclick="bSet(''st'',''all'',this)" data-v="all" data-l="' + $tx.All + '">' + $tx.All + ' (' + $Result.Count + ')</button>' +
        '<button class="chip" data-g="st" title="' + $tx.TitleFail + '" onclick="bSet(''st'',''Fail'',this)" data-v="Fail" data-l="' + $tx.StatusFail + '">' + $tx.StatusFail + ' (' + @($Result | Where-Object { $_.Status -eq 'Fail' }).Count + ')</button>' +
        '<button class="chip" data-g="st" title="' + $tx.TitleNotConfigured + '" onclick="bSet(''st'',''NotConfigured'',this)" data-v="NotConfigured" data-l="' + $tx.StatusNotConfigured + '">' + $tx.StatusNotConfigured + ' (' + @($Result | Where-Object { $_.Status -eq 'NotConfigured' }).Count + ')</button>' +
        '<button class="chip" data-g="st" title="' + $tx.TitleAccepted + '" onclick="bSet(''st'',''Accepted'',this)" data-v="Accepted" data-l="' + $tx.StatusAccepted + '">' + $tx.StatusAccepted + ' (' + $acceptedTotal + ')</button>' +
        '<button class="chip" data-g="st" title="' + $tx.TitlePass + '" onclick="bSet(''st'',''Pass'',this)" data-v="Pass" data-l="' + $tx.StatusPass + '">' + $tx.StatusPass + ' (' + @($Result | Where-Object { $_.Status -eq 'Pass' }).Count + ')</button></span>' +
        '<span class="fchips"><span class="lbl">' + $tx.SeverityLabel + '</span>' +
        '<button class="chip on" data-g="sev" onclick="bSet(''sev'',''all'',this)">' + $tx.All + '</button>' +
        '<button class="chip" data-g="sev" onclick="bSet(''sev'',''High'',this)">' + $tx.SevHigh + '</button>' +
        '<button class="chip" data-g="sev" onclick="bSet(''sev'',''Medium'',this)">' + $tx.SevMedium + '</button>' +
        '<button class="chip" data-g="sev" onclick="bSet(''sev'',''Low'',this)">' + $tx.SevLow + '</button></span>' +
        '<span class="muted small" id="bcount"></span></div>')
    [void]$sb.AppendLine('<script>var BF={q:"",st:"all",sev:"all",pr:"all",tg:"all"};' +
        'function bSet(k,v,btn){if(k==="q"){BF.q=v.toLowerCase();}else{BF[k]=v;if(btn){var b=document.querySelectorAll(".chip[data-g="+k+"]");for(var i=0;i<b.length;i++){b[i].className="chip";}btn.className="chip on";}}bRun();}' +
        'function bRun(){var rows=document.querySelectorAll("#bench tr"),shown=0,total=0,active=BF.q!==""||BF.st!=="all"||BF.sev!=="all",scoped=BF.pr!=="all"||BF.tg!=="all",SK=["Fail","NotConfigured","Accepted","Pass"],sc={all:0,Fail:0,NotConfigured:0,Accepted:0,Pass:0};' +
        'var secs=document.querySelectorAll("#bench details[data-prof]");for(var s=0;s<secs.length;s++){secs[s].style.display=(BF.pr==="all"||secs[s].getAttribute("data-prof")===BF.pr)&&(BF.tg==="all"||secs[s].getAttribute("data-tgt")===BF.tg)?"":"none";}' +
        'for(var i=0;i<rows.length;i++){var r=rows[i];if(r.querySelector("th")){continue;}' +
        'var sec=r.closest("details[data-prof]");if(sec&&sec.style.display==="none"){continue;}' +
        'var rs="";for(var z=0;z<SK.length;z++){if(r.querySelector(".st-"+SK[z])){rs=SK[z];break;}}' +
        'var base=(BF.q===""||r.textContent.toLowerCase().indexOf(BF.q)>=0)&&(BF.sev==="all"||!!r.querySelector(".sev-"+BF.sev));if(base){sc.all++;if(rs){sc[rs]++;}}' +
        'var ok=base&&(BF.st==="all"||rs===BF.st);' +
        'r.style.display=ok?"":"none";total++;if(ok){shown++;}}' +
        'var ch=document.querySelectorAll(".chip[data-g=st]");for(var h=0;h<ch.length;h++){var cv=ch[h].getAttribute("data-v");ch[h].textContent=ch[h].getAttribute("data-l")+" ("+sc[cv]+")";}' +
        'var ds=document.querySelectorAll("#bench details");for(var j=0;j<ds.length;j++){if(active){ds[j].open=true;}}' +
        'var cs=document.querySelectorAll("#bench .cnt");for(var k=0;k<cs.length;k++){var c=cs[k],t=c.getAttribute("data-t"),p=c.parentNode;' +
        'var tb=p.tagName==="SUMMARY"?p.parentNode.querySelector("table"):p.nextElementSibling;var n=0;' +
        'if(tb&&tb.tagName==="TABLE"){for(var m=0;m<tb.rows.length;m++){if(!tb.rows[m].querySelector("th")&&tb.rows[m].style.display!=="none"){n++;}}}' +
        'c.textContent=active?n+"' + $tx.JsOf + '"+t:t;}' +
        'var cr=document.querySelectorAll("#bench .catrow"),KEY={p:"Pass",a:"Accepted",n:"NotConfigured",f:"Fail"};' +
        'for(var a=0;a<cr.length;a++){var row=cr[a],cat=row.getAttribute("data-cat"),bar=row.querySelector(".bar"),lab=row.lastChild,seg=bar.children;' +
        'if(!row.hasAttribute("data-o")){row.setAttribute("data-o",lab.innerHTML);}' +
        'if(!active){lab.innerHTML=row.getAttribute("data-o");for(var b=0;b<seg.length;b++){seg[b].style.width=seg[b].getAttribute("data-w")+"%";}continue;}' +
        'var cn={p:0,a:0,n:0,f:0},sh=0,all=0,trs=row.parentNode.querySelectorAll("tr");' +
        'for(var x=0;x<trs.length;x++){var tr=trs[x];if(tr.querySelector("th")||tr.cells.length<2||tr.cells[1].textContent!==cat){continue;}all++;if(tr.style.display==="none"){continue;}sh++;' +
        'for(var key in KEY){if(tr.querySelector(".st-"+KEY[key])){cn[key]++;}}}' +
        'for(var b2=0;b2<seg.length;b2++){seg[b2].style.width=(sh?100*cn[seg[b2].className]/sh:0)+"%";}' +
        'lab.innerHTML="<b>"+sh+"' + $tx.JsOf + '"+all+"</b> <span class=muted>' + $tx.JsShown + '</span>";}' +
        'document.getElementById("bcount").textContent=active||scoped?shown+"' + $tx.JsOf + '"+total+"' + $tx.JsChecksShown + '":"";}' +
        'function bTb(){var t=document.querySelector(".toolbar");if(t){document.documentElement.style.setProperty("--tb",t.offsetHeight+"px");}}' +
        'window.addEventListener("load",bTb);window.addEventListener("resize",bTb);</script>')
    $toolbarHtml = $sb.ToString($toolbarFrom, $sb.Length - $toolbarFrom)
    $sb.Length = $toolbarFrom
    [void]$sb.Insert($toolbarAt, $toolbarHtml)

    # Details per target and profile
    [void]$sb.AppendLine('<h2>' + $tx.H2Details + '</h2><div id="bench">')
    $first = $true
    foreach ($t in $Target) {
        foreach ($p in $profiles) {
            $rows = @($Result | Where-Object { $_.Target -eq $t.Name -and $_.Profile -eq $p })
            if ($rows.Count -eq 0) { continue }
            $s = $overall | Where-Object { $_.Target -eq $t.Name -and $_.Profile -eq $p } | Select-Object -First 1
            [void]$sb.AppendLine('<details' + $(if ($first) { ' open' } else { '' }) + ' data-prof="' + (& $e $p) + '" data-tgt="' + (& $e $t.Name) + '"><summary>' + (& $e $t.Name) + ' &ndash; ' + (& $e $p) + ' &nbsp;<span class="grade ' + (& $gradeClass $s.Grade) + '">' + $s.Grade + '</span> ' + (Format-GPOBenchmarkScore $s.Score) + ' %</summary>')
            $first = $false

            [void]$sb.AppendLine('<h3>' + $tx.H3Categories + '</h3>')
            foreach ($c in @($Score | Where-Object { $_.Target -eq $t.Name -and $_.Profile -eq $p -and $_.Category -ne '(All)' } | Sort-Object Score, Category)) {
                $n = [math]::Max(1, [int]$c.Checks)
                $w = { param($v) [string]::Format([cultureinfo]::InvariantCulture, '{0:0.##}', (100.0 * $v / $n)) }
                [void]$sb.AppendLine('<div class="catrow" data-cat="' + (& $e $c.Category) + '"><div>' + (& $e $c.Category) + '</div><div class="bar"><i class="p" data-w="' + (& $w $c.Pass) + '" style="width:' + (& $w $c.Pass) + '%"></i><i class="a" data-w="' + (& $w $c.Accepted) + '" style="width:' + (& $w $c.Accepted) +
                    '%"></i><i class="n" data-w="' + (& $w $c.NotConfigured) + '" style="width:' + (& $w $c.NotConfigured) + '%"></i><i class="f" data-w="' + (& $w $c.Fail) + '" style="width:' + (& $w $c.Fail) + '%"></i></div><div class="small"><b>' +
                    (Format-GPOBenchmarkScore $c.Score) + ' %</b> <span class="muted">(' + $c.Pass + '/' + $c.Checks + ')</span></div></div>')
            }

            $rank = @{ Fail = 0; NotConfigured = 1; Accepted = 2; Pass = 3 }
            $line = {
                param($r)
                $gpo = if ($r.SourceGpo) { & $e $r.SourceGpo } else { '<span class="muted">-</span>' }
                if ($r.OverriddenGpo) { $gpo += '<div class="small muted">' + $tx.Overridden + (& $e $r.OverriddenGpo) + '</div>' }
                if ($r.Conditional) { $gpo += '<div class="small cond">' + $tx.CondGpo + '</div>' }
                $hint = ''
                if ($r.Remediation -and $r.Status -in 'Fail', 'NotConfigured') {
                    $remediation = [string]$r.Remediation
                    $germanPrefix = 'Sollwert setzen: '
                    if ($remediation.StartsWith($germanPrefix)) { $remediation = $tx.RemediationPrefix + $remediation.Substring($germanPrefix.Length) }
                    $hint += & $e $remediation
                }
                if ($r.DeviationReason) { $hint += '<div class="small">' + $tx.Justification + (& $e $r.DeviationReason) + '</div>' }
                if ($r.Note) { $hint += '<div class="small muted">' + (& $e $r.Note) + '</div>' }
                $cells = @(
                    ('<b>' + (& $e $r.Title) + '</b><div class="small muted">' + (& $e $r.RuleId) + $(if ($r.Reference) { ' &middot; ' + (& $e $r.Reference) } else { '' }) + '</div>'),
                    (& $e $r.Category), ('<span class="sev-' + $r.Severity + '">' + $severityLabel[$r.Severity] + '</span>'),
                    ('<span class="st st-' + $r.Status + '">' + $statusLabel[$r.Status] + '</span>'),
                    ('<code>' + (& $e $r.Expected) + '</code>'), ('<code>' + (& $e $r.Actual) + '</code>')
                )
                if ($hasSystem) {
                    $systemCell = '<span class="muted">-</span>'
                    if ($r.PSObject.Properties['SystemStatus']) {
                        $systemCell = '<code>' + (& $e $r.SystemActual) + '</code>'
                        if ($r.Consistency) { $systemCell += '<div class="small cons cons-' + $r.Consistency + '">' + $consistencyLabel[$r.Consistency] + '</div>' }
                    }
                    $cells += $systemCell
                }
                $cells + @($gpo, $hint)
            }
            $header = $tx.ColCheck, $tx.ColCategory, $tx.ColSeverity, $tx.ColStatus, $tx.ColExpected, $tx.ColActual, $tx.ColGpo, $tx.ColRecommendation
            if ($hasSystem) { $header = @($header[0..5]) + $tx.ColSystemValue + @($header[6..7]) }
            $open = @($rows | Where-Object { $_.Status -in 'Fail', 'NotConfigured' } | Sort-Object @{ Expression = { $rank[$_.Status] } }, @{ Expression = { -$_.Weight } }, Category, Title)
            $done = @($rows | Where-Object { $_.Status -in 'Pass', 'Accepted' } | Sort-Object Category, Title)
            [void]$sb.AppendLine('<h3>' + $tx.H3Open + '<span class="cnt" data-t="' + $open.Count + '">' + $open.Count + '</span>)</h3>')
            [void]$sb.AppendLine((ConvertTo-HtmlTable -Header $header -Row @($open | ForEach-Object { , (& $line $_) }) -EmptyText $tx.NoDeviations))
            [void]$sb.AppendLine('<details><summary>' + $tx.DoneSummary + '<span class="cnt" data-t="' + $done.Count + '">' + $done.Count + '</span>)</summary>')
            [void]$sb.AppendLine((ConvertTo-HtmlTable -Header $header -Row @($done | ForEach-Object { , (& $line $_) }) -EmptyText $tx.NoneText))
            [void]$sb.AppendLine('</details></details>')
        }
    }

    [void]$sb.AppendLine('</div>')

    # BSI IT-Grundschutz: the requirements behind the checks of the profile BSI
    if ($Bsi.Count -gt 0) {
        $bsiStatus = @{ Met = $tx.BsiMet; TechnicallyMet = $tx.BsiTechnicallyMet; Deviation = $tx.BsiDeviation; NotConfigured = $tx.BsiNotConfigured; Manual = $tx.BsiManual }
        $levelLabel = @{ B = $tx.LevelB; S = $tx.LevelS; H = $tx.LevelH }
        $local = { param($row, $name) $alt = if ($language -eq 'en' -and $row.PSObject.Properties[$name + 'En']) { [string]$row.PSObject.Properties[$name + 'En'].Value } else { '' }; if ($alt) { $alt } else { [string]$row.$name } }
        [void]$sb.AppendLine('<h2>' + $tx.H2Bsi + '</h2>')
        [void]$sb.AppendLine($tx.BsiIntro)
        $blocks = @(Get-GPOBsiBlock)
        if ($blocks.Count -gt 0) {
            $blockRows = @($blocks | ForEach-Object { , @(('<b>' + (& $e $_.Id) + '</b>'), (& $e $_.Name), (& $e (& $local $_ 'Layer')), (& $e (& $local $_ 'Description'))) })
            [void]$sb.AppendLine((ConvertTo-HtmlTable -Header $tx.ColBlock, $tx.ColBlockName, $tx.ColLayer, $tx.ColSubject -Row $blockRows -ColumnWidth '12%', '20%', '16%', '52%'))
        }
        foreach ($t in $Target) {
            $own = @($Bsi | Where-Object { $_.Target -eq $t.Name })
            if ($own.Count -eq 0) { continue }
            $rated = @($own | Where-Object { $_.Status -ne 'Manual' }).Count
            $okCount = @($own | Where-Object { $_.Status -in 'Met', 'TechnicallyMet' }).Count
            [void]$sb.AppendLine('<h3>' + (& $e $t.Name) + ' <span class="muted small">' + ($tx.BsiTargetSummary -f $rated, $own.Count, $okCount) + '</span></h3>')
            foreach ($blockName in @($own | ForEach-Object { $_.Block } | Select-Object -Unique)) {
                $inBlock = @($own | Where-Object { $_.Block -eq $blockName })
                $bsiRows = [System.Collections.Generic.List[object]]::new()
                foreach ($r in ($inBlock | Sort-Object @{ Expression = { switch ($_.Level) { 'B' { 0 } 'S' { 1 } default { 2 } } } }, Requirement)) {
                    $bsiRows.Add(@(
                            ('<b>' + (& $e $r.Requirement) + '</b><div class="small muted">' + (& $e (& $local $r 'Title')) + '</div>'),
                            ('<span class="lvl">' + $r.Level + '</span> ' + $levelLabel[$r.Level]),
                            ('<span class="st st-' + $r.Status + '">' + $bsiStatus[$r.Status] + '</span>'),
                            $(if ($r.Checks -gt 0) { $tx.BsiOf -f $r.Pass, $r.Checks } else { '<span class="muted">-</span>' }),
                            (& $e (& $local $r 'Hint'))
                        ))
                }
                [void]$sb.AppendLine('<h4>' + $tx.H4Block + (& $e $blockName) + '</h4>')
                [void]$sb.AppendLine((ConvertTo-HtmlTable -Header $tx.ColRequirement, $tx.ColLevel, $tx.ColStatus, $tx.ColChecksMet, $tx.ColHint -Row $bsiRows.ToArray()))
            }
        }
    }
    [void]$sb.AppendLine('<h2>' + $tx.H2Method + '</h2><ul class="small">' +
        '<li><b>' + $tx.MethodBasis + '</b> ' + (& $e $Info.Origin) + '</li>' +
        $tx.MethodEffective + $tx.MethodAccount + $tx.MethodWeight + $tx.MethodAccepted +
        $(if ($hasSystem) { $tx.MethodSystem } else { '' }) +
        $tx.MethodCsv + '</ul>')
    [void]$sb.AppendLine('</div>')

    @"
<!DOCTYPE html>
<html lang="$($tx.HtmlLang)"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>$(ConvertTo-HtmlText $title)</title>
<style>
$script:BenchmarkCss
</style></head><body>
$($sb.ToString())
</body></html>
"@
}

function Write-GPOBenchmarkFile {
    <#
    .SYNOPSIS
        Writes SecurityBenchmark.html, BenchmarkResults.csv, BenchmarkScores.csv and BenchmarkRules.csv.
    .DESCRIPTION
        The CSV files (semicolon, UTF-8 with BOM) are flat so that Excel can import them and build pivot tables:
        one row per system, profile and check with numeric columns Weight and Compliant (1 = Pass or Accepted); one row per
        system, profile and category with the counts and scores. Scores use the number format of the current culture.
    .PARAMETER Path
        Output folder.
    .PARAMETER Assessment
        Output of Invoke-GPOBenchmarkAssessment.
    .PARAMETER Rule
        The rules that were evaluated.
    .PARAMETER Info
        Hashtable with Domain, CustomerName, Generated, Version and Origin, and optionally Language (de, default, or en: language of the report).
    .OUTPUTS
        System.Management.Automation.PSCustomObject with the file paths
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][pscustomobject]$Assessment,
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Rule,
        [Parameter(Mandatory)][hashtable]$Info
    )

    $null = New-Item -ItemType Directory -Path $Path -Force
    $htmlPath = Join-Path $Path 'SecurityBenchmark.html'
    $resultPath = Join-Path $Path 'BenchmarkResults.csv'
    $scorePath = Join-Path $Path 'BenchmarkScores.csv'
    $rulePath = Join-Path $Path 'BenchmarkRules.csv'
    $bsi = @(if ($Assessment.PSObject.Properties['Bsi']) { $Assessment.Bsi })
    Write-Utf8File -Path $htmlPath -Content (New-GPOBenchmarkPage -Result $Assessment.Result -Score $Assessment.Score -Target $Assessment.Target -Info $Info -Bsi $bsi)
    $bsiPath = $null
    if ($bsi.Count -gt 0) {
        $bsiPath = Join-Path $Path 'BenchmarkBsi.csv'
        $english = $Info.ContainsKey('Language') -and $Info.Language -eq 'en'
        Write-CsvFile -Path $bsiPath -InputObject @(
            $bsi | Select-Object @{ n = 'Domain'; e = { [string]$Info.Domain } }, @{ n = 'Generated'; e = { [string]$Info.Generated } }, Target, TargetType, Role, Requirement, Block, Level,
            @{ n = 'Title'; e = { if ($english -and $_.PSObject.Properties['TitleEn'] -and $_.TitleEn) { $_.TitleEn } else { $_.Title } } }, Mode, Status, Checks, Pass, Fail, NotConfigured,
            @{ n = 'Hint'; e = { if ($english -and $_.PSObject.Properties['HintEn'] -and $_.HintEn) { $_.HintEn } else { $_.Hint } } }
        )
    }

    $domain = [string]$Info.Domain
    $generated = [string]$Info.Generated
    # The system columns exist only when -ReadSystemState was used, so the files of a normal run keep their layout.
    $hasSystem = @($Assessment.Result | Where-Object { $_.PSObject.Properties['SystemStatus'] }).Count -gt 0
    $resultColumn = @(
        @{ n = 'Domain'; e = { $domain } }, @{ n = 'Generated'; e = { $generated } }
        'Target', 'TargetType', 'Role', 'Profile', 'RuleId', 'Category', 'Title', 'Severity', 'Weight', 'Status', 'Compliant', 'Expected', 'Actual', 'SourceGpo', 'OverriddenGpo', 'Conditional',
        'Reference', 'DeviationReason', 'Note', 'Setting', 'Remediation', 'Origin'
        if ($hasSystem) { 'SystemStatus', 'SystemActual', 'Consistency' }
    )
    Write-CsvFile -Path $resultPath -InputObject @($Assessment.Result | Select-Object $resultColumn)
    $scoreColumn = @(
        @{ n = 'Domain'; e = { $domain } }, @{ n = 'Generated'; e = { $generated } }
        'Target', 'TargetType', 'Role', 'Profile', 'Category', 'Checks', 'Pass', 'Fail', 'NotConfigured', 'Accepted'
        @{ n = 'Score'; e = { if ($null -ne $_.Score) { Format-GPOBenchmarkScore $_.Score } else { '' } } }
        @{ n = 'ScoreConfigured'; e = { if ($null -ne $_.ScoreConfigured) { Format-GPOBenchmarkScore $_.ScoreConfigured } else { '' } } }
        'Grade'
        if ($hasSystem) {
            @{ n = 'SystemScore'; e = { if ($_.PSObject.Properties['SystemScore'] -and $null -ne $_.SystemScore) { Format-GPOBenchmarkScore $_.SystemScore } else { '' } } }
            @{ n = 'SystemGrade'; e = { if ($_.PSObject.Properties['SystemGrade']) { $_.SystemGrade } else { '' } } }
            @{ n = 'Drift'; e = { if ($_.PSObject.Properties['Drift']) { $_.Drift } else { '' } } }
        }
    )
    Write-CsvFile -Path $scorePath -InputObject @($Assessment.Score | Select-Object $scoreColumn)
    Write-CsvFile -Path $rulePath -InputObject @(
        foreach ($entry in $Rule) {
            foreach ($expect in $entry.Expect) {
                [pscustomobject]@{
                    RuleId = $entry.Id; Title = $entry.Title; Category = $entry.Category; Severity = $entry.Severity; Roles = ($entry.Roles -join '+')
                    DomainLevelOnly = $entry.DomainLevelOnly; Profiles = ($expect.Profiles -join '+'); Operator = $expect.Operator
                    Value = $(if ($null -ne $expect.Value) { [string]$expect.Value } else { (@($expect.Values) + @($expect.Allowed) + @($expect.Required)) -join ', ' })
                    Setting = $entry.Key; Reference = $(if ($expect.Reference) { $expect.Reference } else { $entry.Reference }); Origin = $entry.Origin
                }
            }
        })
    [pscustomobject]@{ Html = $htmlPath; Results = $resultPath; Scores = $scorePath; Rules = $rulePath; Bsi = $bsiPath }
}

function Get-GPOBenchmarkRuleSet {
    # Rules of the curated catalogs plus the imported baseline; the default profile is the baseline when one is given.
    [CmdletBinding()]
    param([string]$BaselinePath, [string]$BaselineName, [string[]]$CatalogPath, [string[]]$Profile)

    $rule = @(Get-GPOBenchmarkCatalog -Path $CatalogPath)
    $name = $BaselineName
    if ($BaselinePath) {
        if (-not $name) { $name = Split-Path -Path (Resolve-Path -LiteralPath $BaselinePath).ProviderPath -Leaf }
        $rule += @(ConvertFrom-GPOBaseline -Path $BaselinePath -Name $name)
    }
    $profileName = if ($Profile) { @($Profile) } elseif ($name) { @($name) } else { @('MS-Baseline') }
    [pscustomobject]@{ Rule = $rule; Profile = $profileName; BaselineName = $name }
}

function Invoke-GPOSecurityBenchmark {
    <#
    .SYNOPSIS
        Rates the hardening of the GPOs that apply to domain controllers and member servers against security benchmarks.
    .DESCRIPTION
        Evaluates the effective policy (the GPOs that really apply, in precedence order, with security filtering, disabled
        sections and optional WMI filters) of computers or OUs against the benchmark profiles MS-Baseline, CIS-L1, CIS-L2 and STIG of the
        built-in catalog and/or a Microsoft security baseline that you import from its GPO backups (-BaselinePath, for example from the
        Microsoft Security Compliance Toolkit). The result is a score per system and profile with a grade, written as
        SecurityBenchmark.html (own layout) and as CSV files for Excel and pivot tables (BenchmarkResults.csv, BenchmarkScores.csv,
        BenchmarkRules.csv). Documented, justified deviations (-DeviationFile) count as met and appear with their justification.
        Two sources, which are two parameter sets: -RunPath evaluates a documentation run offline (OUs only: the computers' group membership is not known there)
        and cannot be combined with -Computer, -Domain, -Server, -Credential, -EvaluateWmiFilter or -ReadSystemState; otherwise (default) the domain
        is queried live and computers can be evaluated one by one. The built-in catalog is a curated starter
        set; it is not a certified CIS, STIG or BSI assessment.
    .PARAMETER RunPath
        Run folder of New-GPODocumentation (needs Settings.csv, Inventory.csv, EffectivePolicy.csv and LinkTargets.csv). Evaluates OUs, no domain access needed.
    .PARAMETER Computer
        Computers to evaluate (live), by name or DNS name. They are searched in the whole domain, so no OU is needed. The GPOs are resolved with security filtering for each computer.
    .PARAMETER TargetOu
        Distinguished names of OUs (or the domain) to evaluate as a whole. Default without -Computer: the Domain Controllers OU.
    .PARAMETER Recurse
        Needs -TargetOu and includes everything below the OUs. Live: the Windows Server computers of the OUs and all OUs below them are
        found in AD and rated one by one, with the security filtering of each computer (with -Role only the computers of that role).
        Offline (-RunPath): the OUs below the given OUs are rated as targets of their own, because a run does not list computers.
    .PARAMETER Role
        DomainController or MemberServer. Default: found from the computer (primary group) or from the OU name.
    .PARAMETER Profile
        Profiles to evaluate: MS-Baseline (default), CIS-L1, CIS-L2, STIG or the name of the imported baseline.
    .PARAMETER BaselinePath
        Folder with the GPO backups of a security baseline. Each setting of the baseline becomes a check that expects exactly its value.
    .PARAMETER BaselineName
        Profile name of the imported baseline (default: name of the folder).
    .PARAMETER CatalogPath
        Own catalog files or folders (JSON) instead of the built-in catalog.
    .PARAMETER DeviationFile
        CSV with documented deviations (RuleId, Reason, optional Target, Profile, ApprovedBy, ExpiresOn).
    .PARAMETER EvaluateWmiFilter
        Evaluate the WMI filters on the computers (live, needs administrator rights on them).
    .PARAMETER ReadSystemState
        Additionally reads the effective settings from each computer itself (live, computers only): account policy, user rights and Kerberos policy
        with secedit, the advanced audit policy with auditpol, and the registry values and services of the checks. The report then shows, per check, the
        value on the system next to the GPO result and whether the GPO really took effect. Needs PowerShell remoting and local administrator rights
        on every computer (secedit and auditpol are denied otherwise); -Credential is used for the connection. A computer that cannot be read keeps its GPO result.
    .PARAMETER OutputPath
        Folder for the report and CSV files. Default: a Benchmark_<timestamp> folder in the run folder or in the current folder.
    .PARAMETER CustomerName
        Customer or project name shown in the report.
    .PARAMETER Domain
        DNS name of the domain (live). Default: the domain of the local computer.
    .PARAMETER Server
        Domain controller to use (live).
    .PARAMETER Credential
        Account for the target domain (live), e.g. from an admin forest.
    .PARAMETER Quiet
        Suppress the console summary.
    .PARAMETER Language
        Language of the HTML report: de (German, default) or en (English). The CSV files keep their column names; only the BSI texts follow the language.
    .EXAMPLE
        Invoke-GPOSecurityBenchmark -RunPath .\GPODocumentation\corp.local\20261209-080000 -Profile MS-Baseline, CIS-L1
    .EXAMPLE
        Invoke-GPOSecurityBenchmark -RunPath .\GPODocumentation\corp.local\20261209-080000 -Profile MS-Baseline, BSI -Language en
    .EXAMPLE
        Invoke-GPOSecurityBenchmark -Computer DC01, SRV01 -BaselinePath D:\Baselines\WS2022 -BaselineName MS-WS2022 -DeviationFile .\Deviations.csv
    .EXAMPLE
        Invoke-GPOSecurityBenchmark -Computer SRV01 -Profile MS-Baseline, CIS-L1, CIS-L2, STIG, BSI
    .EXAMPLE
        Invoke-GPOSecurityBenchmark -TargetOu 'OU=Server,DC=corp,DC=local' -Recurse -Role MemberServer -Profile MS-Baseline, CIS-L1
    .EXAMPLE
        Invoke-GPOSecurityBenchmark -Computer DC01, SRV01 -Profile MS-Baseline, CIS-L1 -ReadSystemState -Credential (Get-Credential)
    .OUTPUTS
        System.Management.Automation.PSCustomObject
    #>
    [CmdletBinding(DefaultParameterSetName = 'Live')]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory, ParameterSetName = 'Run')]
        [ValidateScript({ if (Test-Path -LiteralPath $_ -PathType Container) { $true } else { throw "The run folder '$_' does not exist." } })]
        [string]$RunPath,

        [Parameter(ParameterSetName = 'Live')]
        [ValidateNotNullOrEmpty()]
        [string[]]$Computer,

        [ValidateNotNullOrEmpty()]
        [string[]]$TargetOu,

        [switch]$Recurse,

        [ValidateSet('DomainController', 'MemberServer')]
        [string]$Role,

        [ValidateNotNullOrEmpty()]
        [string[]]$Profile,

        [ValidateScript({ if (Test-Path -LiteralPath $_ -PathType Container) { $true } else { throw "The baseline folder '$_' does not exist." } })]
        [string]$BaselinePath,

        [ValidateNotNullOrEmpty()]
        [string]$BaselineName,

        [string[]]$CatalogPath,

        [ValidateScript({ if (Test-Path -LiteralPath $_ -PathType Leaf) { $true } else { throw "The deviation file '$_' does not exist." } })]
        [string]$DeviationFile,

        [Parameter(ParameterSetName = 'Live')]
        [switch]$EvaluateWmiFilter,

        [Parameter(ParameterSetName = 'Live')]
        [switch]$ReadSystemState,

        [ValidateScript({ Assert-FolderPath $_ })]
        [string]$OutputPath,

        [ValidateLength(0, 100)]
        [string]$CustomerName,

        [Parameter(ParameterSetName = 'Live')]
        [ValidateScript({ Assert-DnsHostName $_ 'domain name' })]
        [string]$Domain,

        [Parameter(ParameterSetName = 'Live')]
        [ValidateScript({ Assert-DnsHostName $_ 'server name' })]
        [string]$Server,

        [Parameter(ParameterSetName = 'Live')]
        [pscredential]$Credential,

        [switch]$Quiet,

        [ValidateSet('de', 'en')]
        [string]$Language = 'de'
    )

    if ($ReadSystemState -and -not $Computer -and -not $Recurse) {
        throw '-ReadSystemState reads the computers themselves: specify -Computer, or -TargetOu together with -Recurse. An OU as a whole has no system to read.'
    }
    Assert-ValidCredential -Credential $Credential
    if ($Recurse -and -not $TargetOu) { throw '-Recurse needs -TargetOu: the OUs (including all OUs below them) whose Windows Server computers are rated.' }
    $set = Get-GPOBenchmarkRuleSet -BaselinePath $BaselinePath -BaselineName $BaselineName -CatalogPath $CatalogPath -Profile $Profile
    $deviation = @(if ($DeviationFile) { Import-GPOBenchmarkDeviation -Path $DeviationFile })
    if ($OutputPath) { $OutputPath = $PSCmdlet.GetUnresolvedProviderPathFromPSPath($OutputPath) }
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $origin = 'Curated starter catalog of the module' + $(if ($CatalogPath) { ' (replaced by your catalog files)' } else { '' }) +
    $(if ($set.BaselineName) { '; imported baseline: ' + $set.BaselineName } else { '' }) + '. Not a certified CIS, DISA STIG or BSI assessment.'
    $info = @{
        Domain = ''; CustomerName = $CustomerName; Generated = (Get-Date).ToString('yyyy-MM-dd HH:mm'); Origin = $origin
        Version = [string]$ExecutionContext.SessionState.Module.Version; Language = $Language
    }

    if ($RunPath) {
        $runInput = Get-GPOBenchmarkRunInput -Path $RunPath
        $run = $runInput.Run
        $info.Domain = $run.Domain
        $effective = $runInput.Effective
        $inventory = $runInput.Inventory
        $targetDn = $runInput.TargetDn
        $domainDn = $runInput.DomainDn
        $ou = if ($TargetOu) { $TargetOu } else { @($targetDn | Where-Object { $_ -match '^OU=Domain Controllers,' } | Select-Object -First 1) }
        if (-not $ou) { throw 'No OU to evaluate: specify -TargetOu (the Domain Controllers OU was not found in the run).' }
        if ($Recurse) { $ou = @(Get-GPOBenchmarkSubOu -TargetOu $ou -KnownDn $targetDn) }
        $settingsById = $runInput.SettingsById
        $reader = New-GPOSettingReader -Lookup $settingsById -AsArray
        $roleParameter = @{}
        if ($Role) { $roleParameter.Role = $Role }
        $assessment = Invoke-GPOBenchmarkAssessment -TargetOu $ou @roleParameter -Inventory $inventory -EffectiveOrder $effective -ContainerDn $targetDn -DomainDn $domainDn `
            -GetSetting $reader -Rule $set.Rule -Profile $set.Profile -Deviation $deviation
        if (-not $OutputPath) { $OutputPath = Join-Path $run.Path 'Benchmark' }
    } else {
        Import-GPORequiredModule -Name 'GroupPolicy', 'ActiveDirectory'
        $target = Resolve-GPOTarget -Domain $Domain -Server $Server -Credential $Credential
        $info.Domain = $target.Domain
        $parameters = @{
            Domain = $target.Domain; Server = $target.Server; Credential = $Credential; Computer = $Computer; TargetOu = $TargetOu; Role = $Role; Recurse = $Recurse
            EvaluateWmiFilter = $EvaluateWmiFilter; ReadSystemState = $ReadSystemState; Rule = $set.Rule; Profile = $set.Profile; Deviation = $deviation
        }
        $assessment = Invoke-AsCredential -Credential $Credential -ArgumentList (, $parameters) -ScriptBlock {
            param($p)
            Invoke-GPOBenchmarkCore @p
        }
        if (-not $OutputPath) { $OutputPath = Join-Path (Join-Path (Get-Location).Path 'GPODocumentation') ('{0}\Benchmark_{1}' -f $target.Domain, $stamp) }
    }

    $files = Write-GPOBenchmarkFile -Path $OutputPath -Assessment $assessment -Rule $set.Rule -Info $info
    if (-not $Quiet) { Show-GPOBenchmarkSummary -Assessment $assessment -Path $files.Html }
    [pscustomobject]@{
        Domain = $info.Domain;         Profile = $set.Profile; ReportPath = $files.Html; ResultsPath = $files.Results; ScoresPath = $files.Scores; RulesPath = $files.Rules; BsiPath = $files.Bsi
        Score = @($assessment.Score | Where-Object { $_.Category -eq '(All)' } | ForEach-Object {
                if ($_.PSObject.Properties['SystemScore']) {
                    $_ | Select-Object Target, Role, Profile, Checks, Pass, Fail, NotConfigured, Accepted, Score, ScoreConfigured, Grade, SystemScore, SystemGrade, Drift
                } else {
                    $_ | Select-Object Target, Role, Profile, Checks, Pass, Fail, NotConfigured, Accepted, Score, ScoreConfigured, Grade
                }
            })
        Result = $assessment.Result
    }
}

function Get-GPOOuComputer {
    <#
    .SYNOPSIS
        Finds the Windows Server computers in OUs, including all OUs below them.
    .DESCRIPTION
        Searches each OU with a subtree search (the OU and every sub OU) for computer accounts whose operating system starts with
        "Windows Server". Returns the computer names without duplicates. Client computers are left out.
    .PARAMETER TargetOu
        Distinguished names of the OUs (or the domain).
    .PARAMETER Domain
        DNS name of the domain.
    .PARAMETER Server
        Optional domain controller to query.
    .OUTPUTS
        System.String
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][string[]]$TargetOu,
        [string]$Domain,
        [string]$Server
    )

    $adc = @{}
    if ($Server) { $adc.Server = $Server } elseif ($Domain) { $adc.Server = $Domain }
    $seen = @{}
    foreach ($dn in $TargetOu) {
        $found = @(Get-ADComputer -Filter 'OperatingSystem -like "Windows Server*"' -SearchBase $dn -SearchScope Subtree -Properties OperatingSystem @adc -ErrorAction Stop)
        if ($found.Count -eq 0) { Write-Warning "No Windows Server computer was found in '$dn' and the OUs below it." }
        foreach ($computer in $found) {
            $name = [string]$computer.Name
            if ($name -and -not $seen.ContainsKey($name.ToLowerInvariant())) { $seen[$name.ToLowerInvariant()] = $true; $name }
        }
    }
}

function Get-GPOBenchmarkSubOu {
    <#
    .SYNOPSIS
        Expands OUs with all OUs below them (from the link targets of a documentation run).
    .DESCRIPTION
        Offline counterpart of Get-GPOOuComputer: a documentation run does not contain computers, so the sub OUs are rated as
        targets of their own. Returns the given OUs first, then the sub OUs sorted by name.
    .PARAMETER TargetOu
        Distinguished names of the OUs.
    .PARAMETER KnownDn
        Distinguished names of all OUs of the run.
    .OUTPUTS
        System.String
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)][string[]]$TargetOu,
        [Parameter(Mandatory)][AllowEmptyCollection()][string[]]$KnownDn
    )

    $seen = @{}
    foreach ($dn in $TargetOu) {
        if (-not $seen.ContainsKey($dn.ToLowerInvariant())) { $seen[$dn.ToLowerInvariant()] = $true; $dn }
        $suffix = ',' + $dn.ToLowerInvariant()
        foreach ($known in ($KnownDn | Where-Object { $_.ToLowerInvariant().EndsWith($suffix) } | Sort-Object)) {
            if (-not $seen.ContainsKey($known.ToLowerInvariant())) { $seen[$known.ToLowerInvariant()] = $true; $known }
        }
    }
}

function Resolve-GPOBenchmarkLiveTarget {
    <#
    .SYNOPSIS
        Turns -Computer, -TargetOu and -Recurse into computer contexts and OU targets.
    .DESCRIPTION
        Named computers are searched in the whole domain. With -Recurse the Windows Server computers of every -TargetOu and of all
        OUs below it are rated one by one (security filtering of each computer included) instead of the OU as a whole; with a
        -Role only the computers of that role are kept. Without computers and OUs the Domain Controllers OU is used.
    .OUTPUTS
        System.Management.Automation.PSCustomObject with Context and Ou
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [string[]]$Computer,
        [string[]]$TargetOu,
        [string]$Role,
        [switch]$Recurse,
        [Parameter(Mandatory)][string]$Domain,
        [Parameter(Mandatory)][string]$Server,
        [Parameter(Mandatory)][AllowEmptyCollection()][string[]]$ContainerDn,
        [Parameter(Mandatory)][string]$NoTargetMessage
    )

    $common = @{ Domain = $Domain; Server = $Server }
    $context = [System.Collections.Generic.List[object]]::new()
    $named = @{}
    foreach ($name in @($Computer | Where-Object { $_ })) {
        $item = Get-GPOComputerContext -ComputerName $name @common
        if (-not $named.ContainsKey($item.Name.ToLowerInvariant())) { $named[$item.Name.ToLowerInvariant()] = $true; $context.Add($item) }
    }
    $ou = @($TargetOu | Where-Object { $_ })
    if ($Recurse -and $ou.Count -gt 0) {
        foreach ($name in @(Get-GPOOuComputer -TargetOu $ou @common)) {
            if ($named.ContainsKey($name.ToLowerInvariant())) { continue }
            $item = Get-GPOComputerContext -ComputerName $name @common
            $itemRole = if ($item.IsDomainController) { 'DomainController' } else { 'MemberServer' }
            if ($Role -and $itemRole -ne $Role) { continue }
            $named[$item.Name.ToLowerInvariant()] = $true
            $context.Add($item)
        }
        $ou = @()
        if ($context.Count -eq 0) { throw $NoTargetMessage }
    }
    if ($context.Count -eq 0 -and $ou.Count -eq 0) {
        $ou = @($ContainerDn | Where-Object { $_ -match '^OU=Domain Controllers,' } | Select-Object -First 1)
        if ($ou.Count -eq 0) { throw $NoTargetMessage }
    }
    [pscustomobject]@{ Context = $context.ToArray(); Ou = $ou }
}

function Invoke-GPOBenchmarkCore {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$Domain,
        [Parameter(Mandatory)][string]$Server,
        [pscredential]$Credential,
        [string[]]$Computer,
        [string[]]$TargetOu,
        [string]$Role,
        [switch]$Recurse,
        [switch]$EvaluateWmiFilter,
        [switch]$ReadSystemState,
        [Parameter(Mandatory)][object[]]$Rule,
        [Parameter(Mandatory)][string[]]$Profile,
        [object[]]$Deviation = @()
    )

    $common = @{ Domain = $Domain; Server = $Server }
    $adCredential = @{}
    if ($Credential) { $adCredential.Credential = $Credential }
    $inventory = @(Get-GPOInventory @common)
    $containers = @(Get-GPOContainerInventory @common @adCredential)
    $effective = @(Get-GPOEffectiveOrder -Container $containers)
    $containerDn = @($containers | Where-Object { $_.Scope -ne 'Site' } | ForEach-Object { $_.DistinguishedName })
    $domainDn = [string](@($containers | Where-Object { $_.Scope -eq 'Domain' } | ForEach-Object { $_.DistinguishedName } | Select-Object -First 1)[0])
    $wmiFilter = @()
    if (@($inventory | Where-Object { $_.WmiFilterName }).Count -gt 0) {
        try { $wmiFilter = @(Get-GPOWmiFilterInventory @common) } catch { Write-Warning "The WMI filters could not be read: $($_.Exception.Message)" }
    }
    $liveTarget = Resolve-GPOBenchmarkLiveTarget -Computer $Computer -TargetOu $TargetOu -Role $Role -Recurse:$Recurse -Domain $Domain -Server $Server -ContainerDn $containerDn `
        -NoTargetMessage 'No target: specify -Computer or -TargetOu (the Domain Controllers OU was not found, or no Windows Server computer was found below the OU).'
    $context = @($liveTarget.Context)
    $ou = @($liveTarget.Ou)
    if ($ReadSystemState -and $context.Count -eq 0) {
        throw '-ReadSystemState reads the computers themselves: specify -Computer, or -TargetOu together with -Recurse. An OU as a whole has no system to read.'
    }
    $nameById = @{}
    foreach ($gpo in $inventory) { $nameById[([string]$gpo.Id).ToLowerInvariant()] = $gpo.DisplayName }
    $reader = {
        param($id)
        $applied = [pscustomobject]@{ GPOName = $nameById[$id]; GPOID = $id }
        @(Get-GroupPolicySettings -AppliedGPOs @($applied) @common)
    }
    $roleParameter = @{}
    if ($Role) { $roleParameter.Role = $Role }
    $systemParameter = @{}
    if ($ReadSystemState) {
        $systemParameter.ReadSystemState = $true
        if ($Credential) { $systemParameter.Credential = $Credential }
    }
    Invoke-GPOBenchmarkAssessment -Computer $context -TargetOu $ou @roleParameter @systemParameter -Inventory $inventory -EffectiveOrder $effective -ContainerDn $containerDn -DomainDn $domainDn `
        -WmiFilter $wmiFilter -EvaluateWmi:$EvaluateWmiFilter -GetSetting $reader -Rule $Rule -Profile $Profile -Deviation $Deviation
}

function Invoke-GPOBenchmarkForRun {
    <#
    .SYNOPSIS
        Runs the benchmark with the data of a running documentation and writes the report files into the run folder.
    .DESCRIPTION
        Used by New-GPODocumentation -Benchmark. The GPO settings, inventory (with permissions), links and WMI filters are the
        ones that were just read, so the benchmark costs no additional GPO report. Computers are resolved from AD; without computers and
        OUs the Domain Controllers OU is evaluated.
    .OUTPUTS
        System.Management.Automation.PSCustomObject with Assessment, Files and Summary (one line for the index)
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$RunPath,
        [Parameter(Mandatory)][string]$Domain,
        [Parameter(Mandatory)][string]$Server,
        [string]$CustomerName,
        [Parameter(Mandatory)][object[]]$Inventory,
        [Parameter(Mandatory)][object[]]$EffectiveOrder,
        [Parameter(Mandatory)][object[]]$Container,
        [Parameter(Mandatory)][hashtable]$SettingsById,
        [AllowEmptyCollection()][object[]]$WmiFilter = @(),
        [string[]]$Profile,
        [string[]]$Computer,
        [string[]]$TargetOu,
        [switch]$Recurse,
        [string]$BaselinePath,
        [string]$BaselineName,
        [string[]]$CatalogPath,
        [string]$DeviationFile,
        [switch]$EvaluateWmi,
        [ValidateSet('de', 'en')]
        [string]$Language = 'de'
    )

    $set = Get-GPOBenchmarkRuleSet -BaselinePath $BaselinePath -BaselineName $BaselineName -CatalogPath $CatalogPath -Profile $Profile
    $deviation = @(if ($DeviationFile) { Import-GPOBenchmarkDeviation -Path $DeviationFile })
    $containerDn = @($Container | Where-Object { $_.Scope -ne 'Site' } | ForEach-Object { $_.DistinguishedName })
    $domainDn = [string](@($Container | Where-Object { $_.Scope -eq 'Domain' } | ForEach-Object { $_.DistinguishedName } | Select-Object -First 1)[0])
    $liveTarget = Resolve-GPOBenchmarkLiveTarget -Computer $Computer -TargetOu $TargetOu -Recurse:$Recurse -Domain $Domain -Server $Server -ContainerDn $containerDn `
        -NoTargetMessage 'No benchmark target: specify -BenchmarkComputer or -BenchmarkTargetOu (the Domain Controllers OU was not found, or no Windows Server computer was found below the OU).'
    $context = @($liveTarget.Context)
    $ou = @($liveTarget.Ou)
    $lookup = @{}
    foreach ($key in $SettingsById.Keys) { $lookup[([string]$key).ToLowerInvariant()] = $SettingsById[$key] }
    $reader = New-GPOSettingReader -Lookup $lookup
    $assessment = Invoke-GPOBenchmarkAssessment -Computer $context -TargetOu $ou -Inventory $Inventory -EffectiveOrder $EffectiveOrder -ContainerDn $containerDn -DomainDn $domainDn `
        -WmiFilter $WmiFilter -EvaluateWmi:$EvaluateWmi -GetSetting $reader -Rule $set.Rule -Profile $set.Profile -Deviation $deviation
    $origin = 'Curated starter catalog of the module' + $(if ($CatalogPath) { ' (replaced by your catalog files)' } else { '' }) + $(if ($set.BaselineName) { '; imported baseline: ' + $set.BaselineName } else { '' }) + '. Not a certified CIS, DISA STIG or BSI assessment.'
    $info = @{
        Domain = $Domain; CustomerName = $CustomerName; Generated = (Get-Date).ToString('yyyy-MM-dd HH:mm'); Origin = $origin
        Version = [string]$ExecutionContext.SessionState.Module.Version; Language = $Language
    }
    $files = Write-GPOBenchmarkFile -Path $RunPath -Assessment $assessment -Rule $set.Rule -Info $info
    $line = @($assessment.Score | Where-Object { $_.Category -eq '(All)' } | ForEach-Object { '{0} / {1}: {2} % ({3})' -f $_.Target, $_.Profile, (Format-GPOBenchmarkScore $_.Score), $_.Grade }) -join '; '
    [pscustomobject]@{ Assessment = $assessment; Files = $files; Summary = $line }
}

function Show-GPOBenchmarkSummary {
    [CmdletBinding()]
    param([Parameter(Mandatory)][pscustomobject]$Assessment, [Parameter(Mandatory)][string]$Path)

    Write-ConsoleSection -Title 'Security benchmark'
    $overall = @($Assessment.Score | Where-Object { $_.Category -eq '(All)' })
    $hasSystem = @($overall | Where-Object { $_.PSObject.Properties['SystemScore'] }).Count -gt 0
    $row = @($overall | ForEach-Object {
            $cells = @($_.Target, $_.Role, $_.Profile, ('{0} %' -f (Format-GPOBenchmarkScore $_.Score)), $_.Grade, $_.Pass, $_.Fail, $_.NotConfigured, $_.Accepted)
            if ($hasSystem) {
                $cells += $(if ($_.PSObject.Properties['SystemScore']) { '{0} % ({1})' -f (Format-GPOBenchmarkScore $_.SystemScore), $_.SystemGrade } else { '-' })
                $cells += $(if ($_.PSObject.Properties['Drift']) { [string]$_.Drift } else { '-' })
            }
            , $cells
        })
    $color = @($overall | ForEach-Object { switch ($_.Grade) { 'A' { 'Green' } 'B' { 'Green' } 'C' { 'Yellow' } default { 'Red' } } })
    $column = @('System', 'Role', 'Profile', 'Score', 'Grade', 'Pass', 'Fail', 'NotCfg', 'Accepted')
    if ($hasSystem) { $column += 'System-Ist', 'Drift' }
    Write-ConsoleTable -Column $column -Row $row -RowColor $color
    Write-ConsoleLine ''
    Write-ConsoleLine ('  Report: {0}' -f $Path)
}

#endregion

# Only the commands an administrator uses on their own are exported. Everything else is an internal building block
# (listed in docs/reference.md); the tests reach it through Tests/GPODocumentation.TestHelper.ps1.
Export-ModuleMember -Function @(
    # document
    'New-GPODocumentation', 'Invoke-GPODocumentationBatch', 'Send-GPODocumentationNotification',
    # compare
    'Compare-GPODocumentation', 'Compare-GPO', 'Compare-GPOReportFile', 'Compare-GroupPolicySettings',
    # analyze
    'Get-EmptyGPO', 'Get-GPOCpassword', 'Get-GPORegistryPolicy', 'Get-GPOEffectivePolicy', 'Invoke-GPOSecurityBenchmark', 'New-GPOBenchmarkCatalog',
    # integrity and housekeeping
    'Test-GPODocumentationIntegrity', 'Write-GPORunManifest', 'Remove-GPOOldRun',
    # console views of existing results
    'Show-GPODocumentationSummary', 'Show-GPORunComparison', 'Show-GPOSettingComparison',
    # target and credential helpers that are useful on their own
    'Resolve-GPOTarget', 'Invoke-AsCredential'
)
