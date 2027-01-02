unit frmmainu;

{$mode objfpc}{$H+}

// The main window. It is the size of a phone and shows one screen at a time;
// the screens are the pages of a TNotebook. The phone version follows it.

interface

uses
  LCLVersion, Classes, SysUtils, ComCtrls, Forms, Controls, Graphics, Dialogs, ExtCtrls, Menus,
  Buttons, StdCtrls, Spin, Grids, LCLType, LCLIntf, LCLProc, LMessages, Clipbrd, XMLPropStorage, SafeSettings,
  InkEdit, Math, UnlockShow, StatusLine, LoginTyper, HotKeyBox, HIDHotkey, HIDMouseAndKeyInput, WindowManager,
  WindowManagerIntf, Toast, InfoBar, FileEye, VaultStore, VaultCrypt, VaultOpener, VaultLog, frmlogu, PasswordAudit,
  OneTimeCode, KindFields, KindTexts, FidoKeys, loginwatch, SeenLogins, PhoneLink, PhoneJob, PhoneList, frmloginpopupu, frmsaveloginu, frmphonewinu, frmfilesu, FileAssMan,
  FileAssInstance, FATypes, FAInstanceCore, FAMenuCore, FileAssMenu,
  CrossDragDropHelpers, ChangePage, SitePictures, ScrollPlace, HoustonComponents;

type

  // which entries the list is narrowed down to
  TKindShown = (ksAll, ksSites, ksNotes, ksCards, ksPeople);
  // what the mouse is over in a row of the list
  TRowPart = (rpNone, rpRow, rpText, rpUser, rpPassword, rpSite, rpChange, rpCode);

  { TfrmMain }

  TfrmMain = class(TForm)
    FileAss: TFileAssMan;
    HoustonLink: THoustonLink;
    Updater: THoustonUpdater;
    OneCopy: TFileAssInstance;
    dragUser: TCrossDragDropSource;
    dragPassword: TCrossDragDropSource;
    dragPasswordBox: TCrossDragDropSource;
    dragCode: TCrossDragDropSource;
    dragURL: TCrossDragDropSource;
    dragGenerated: TCrossDragDropSource;
    btnCopyURL: TSpeedButton;
    chkKeepInTray: TCheckBox;
    chkAutostart: TCheckBox;
    chkAssociate: TCheckBox;
    chkFileMenu: TCheckBox;
    chkKeyAtOnce: TCheckBox;
    btnBrowsers: TButton;
    btnQuietSites: TButton;
    chkAutoPopup: TCheckBox;
    chkLockWithDesktop: TCheckBox;
    chkLockWithPhone: TCheckBox;
    Screens: TNotebook;
    pgLock: TPage;
    imgLock: TImage;
    lblLockTitle: TLabel;
    lblLockInfo: TLabel;
    edtMaster: TEdit;
    btnUnlock: TButton;
    btnFirstNew: TButton;
    btnFirstPhone: TButton;
    btnFirstCopy: TButton;
    lblFirstNote: TLabel;
    btnFirstUpdate: TButton;
    btnFirstQuit: TButton;
    pgList: TPage;
    pnlTopList: TPanel;
    btnMenu: TSpeedButton;
    btnAdd: TSpeedButton;
    btnLock: TSpeedButton;
    btnClearFind: TSpeedButton;
    edtFind: TEdit;
    lblListInfo: TLabel;
    pnlKinds: TPanel;
    btnKindAll: TToggleBox;
    btnKindSites: TToggleBox;
    btnKindNotes: TToggleBox;
    btnKindCards: TToggleBox;
    btnKindPeople: TToggleBox;
    lblNothing: TLabel;
    grdList: TDrawGrid;
    pgEntry: TPage;
    pnlTopEntry: TPanel;
    lblEntry: TLabel;
    btnBackEntry: TSpeedButton;
    btnSave: TSpeedButton;
    btnFavorite: TSpeedButton;
    btnMore: TSpeedButton;
    scrEntry: TScrollBox;
    pnlName: TPanel;
    lblName: TLabel;
    edtName: TEdit;
    pnlUser: TPanel;
    lblUser: TLabel;
    pnlUserBtns: TPanel;
    btnCopyUser: TSpeedButton;
    edtUser: TEdit;
    pnlPassword: TPanel;
    lblPassword: TLabel;
    pnlPasswordBtns: TPanel;
    btnCopyPassword: TSpeedButton;
    btnReveal: TSpeedButton;
    btnNewPassword: TSpeedButton;
    edtPassword: TEdit;
    pnlCode: TPanel;
    lblCode: TLabel;
    lblCodeHead: TLabel;
    pbxGlass: TPaintBox;
    btnCopyCode: TSpeedButton;
    pnlURL: TPanel;
    lblURL: TLabel;
    pnlURLBtns: TPanel;
    btnOpenSite: TSpeedButton;
    edtURL: TEdit;
    pnlSecret: TPanel;
    lblSecret: TLabel;
    edtSecret: TEdit;
    pnlGroup: TPanel;
    lblGroup: TLabel;
    edtGroup: TComboBox;
    pnlNotes: TPanel;
    lblNotes: TLabel;
    edtNotes: TMemo;
    pnlFiles: TPanel;
    pnlFilesTop: TPanel;
    lblFiles: TLabel;
    btnFileAdd: TSpeedButton;
    btnFilesView: TSpeedButton;
    btnFileRemove: TSpeedButton;
    lstFiles: TListBox;
    lblEntryInfo: TLabel;
    pgGenerate: TPage;
    pnlTopGenerate: TPanel;
    lblGenerate: TLabel;
    btnBackGenerate: TSpeedButton;
    scrGenerate: TScrollBox;
    edtPassGen: TInkEdit;
    lblStrength: TLabel;
    pbStrength: TPaintBox;
    lblMade: TLabel;
    grdMade: TDrawGrid;
    btnPwGen: TButton;
    btnUsePassword: TButton;
    btnCopyGen: TButton;
    pnlseChars: TPanel;
    lblseChars: TLabel;
    seChars: TSpinEdit;
    chkPWGupperCase: TCheckBox;
    chkPWGlowerCase: TCheckBox;
    chkPWGnumbers: TCheckBox;
    chkPWGsymbols: TCheckBox;
    pnlSpecialChars: TPanel;
    lblSpecialChars: TLabel;
    edtSpecialChars: TEdit;
    chkPWGreUseChars: TCheckBox;
    chkPWGExcludeSimilar: TCheckBox;
    pgAudit: TPage;
    pnlTopAudit: TPanel;
    lblAudit: TLabel;
    btnBackAudit: TSpeedButton;
    lblAuditInfo: TLabel;
    btnLeakSite: TButton;
    grdAudit: TDrawGrid;
    btnHelpAudit: TSpeedButton;
    btnHelpGenerate: TSpeedButton;
    pgCodes: TPage;
    pnlTopCodes: TPanel;
    lblCodes: TLabel;
    btnBackCodes: TSpeedButton;
    btnHelpCodes: TSpeedButton;
    lblCodesInfo: TLabel;
    btnScanCodes: TButton;
    btnFileCodes: TButton;
    grdCodes: TDrawGrid;
    dlgCodes: TOpenDialog;
    pnlSecretBtns: TPanel;
    btnHelpSecret: TSpeedButton;
    btnScanSecret: TSpeedButton;
    pgSettings: TPage;
    pnlTopSettings: TPanel;
    lblSettings: TLabel;
    btnBackSettings: TSpeedButton;
    scrSettings: TScrollBox;
    pnlseLockAfter: TPanel;
    lblseLockAfter: TLabel;
    seLockAfter: TSpinEdit;
    pnlseClipSeconds: TPanel;
    lblseClipSeconds: TLabel;
    seClipSeconds: TSpinEdit;
    pnlseMaxAge: TPanel;
    lblseMaxAge: TLabel;
    seMaxAge: TSpinEdit;
    lblHotkeys: TLabel;
    lblGroupLock: TLabel;
    lblGroupPasswords: TLabel;
    lblGroupOffer: TLabel;
    lblGroupWindow: TLabel;
    lblGroupVault: TLabel;
    pnlHotTypUser: TPanel;
    lblHotTypUser: TLabel;
    hkFindLogin: HotKeyBox.THotKey;
    pnlHotTypPass: TPanel;
    lblHotTypPass: TLabel;
    hkTypePassword: HotKeyBox.THotKey;
    pnlHotGenNewPass: TPanel;
    lblHotGenNewPass: TLabel;
    hkNewPassword: HotKeyBox.THotKey;
    pnlHotTypNewPass: TPanel;
    lblHotTypNewPass: TLabel;
    hkTypeNew: HotKeyBox.THotKey;
    lblHotkeyInfo: TLabel;
    btnChangeMaster: TButton;
    btnRecoveryWords: TButton;
    btnRecoveryUnlock: TButton;
    btnKeyUnlock: TButton;
    btnSecurityKeys: TButton;
    btnPhone: TButton;
    btnImport: TButton;
    btnExport: TButton;
    chkIcons: TCheckBox;
    chkPlainPages: TCheckBox;
    chkUpdates: TCheckBox;
    btnBackups: TButton;
    imlIcons: TImageList;
    mnuMain: TPopupMenu;
    mnuAdd: TPopupMenu;
    mnuAddLogin: TMenuItem;
    mnuAddNote: TMenuItem;
    mnuAddCard: TMenuItem;
    mnuAddPerson: TMenuItem;
    mnuNewLogin: TMenuItem;
    mnuNewNote: TMenuItem;
    mnuNewCard: TMenuItem;
    mnuNewPerson: TMenuItem;
    mnuGenerator: TMenuItem;
    mnuAudit: TMenuItem;
    mnuCodes: TMenuItem;
    mnuTrash: TMenuItem;
    pgTrash: TPage;
    pnlTopTrash: TPanel;
    btnBackTrash: TSpeedButton;
    imgTrash: TImage;
    lblTrash: TLabel;
    btnEmptyTrash: TButton;
    lblTrashInfo: TLabel;
    grdTrash: TDrawGrid;
    pnlTrashEmpty: TPanel;
    imgTrashEmpty: TImage;
    lblTrashEmpty: TLabel;
    pnlTrashBar: TPanel;
    btnRestore: TButton;
    btnPurge: TButton;
    mnuSep1: TMenuItem;
    mnuImport: TMenuItem;
    mnuPhone: TMenuItem;
    mnuSettings: TMenuItem;
    mnuLog: TMenuItem;
    mnuUpdate: TMenuItem;
    mnuAbout: TMenuItem;
    barStatus: TStatusBar;
    mnuSep2: TMenuItem;
    mnuLock: TMenuItem;
    mnuQuit: TMenuItem;
    mnuEntry: TPopupMenu;
    mnuMade: TPopupMenu;
    mnuChangePage: TMenuItem;
    mnuHistory: TMenuItem;
    mnuPrograms: TMenuItem;
    mnuSep3: TMenuItem;
    mnuDelete: TMenuItem;
    mnuTray: TPopupMenu;
    mnuTrayOpen: TMenuItem;
    mnuTrayLock: TMenuItem;
    mnuTrayQuit: TMenuItem;
    TrayIcon1: TTrayIcon;
    tmrClick: TTimer;
    tmrSettle: TTimer;
    tmrSecond: TTimer;
    tmrGlass: TTimer;
    keyFindLogin: THIDHotkey;
    keyTypePassword: THIDHotkey;
    keyNewPassword: THIDHotkey;
    keyTypeNew: THIDHotkey;
    dlgCsv: TOpenDialog;
    dlgVaultCopy: TOpenDialog;
    dlgAttach: TOpenDialog;
    dlgSaveFile: TSaveDialog;
    XMLPropStorage: TXMLPropStorage;
    procedure EntryEdited(Sender: TObject);
    procedure FormCloseQuery(Sender: TObject; var CanClose: boolean);
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: word; Shift: TShiftState);
    procedure HotkeyChange(Sender: TObject);
    procedure FormDeactivate(Sender: TObject);
    procedure XMLPropStorageRestoreProperties(Sender: TObject);
    procedure XMLPropStorageSaveProperties(Sender: TObject);
    procedure XMLPropStorageSavingProperties(Sender: TObject);
    procedure HomeWatchTimer(Sender: TObject);
    procedure TellAboutMounting;
    // A second copy of Agneta, which only hands over and ends.
    function Bystander: boolean;
    procedure btnBackClick(Sender: TObject);
    procedure btnBackupsClick(Sender: TObject);
    procedure btnExportClick(Sender: TObject);
    procedure chkIconsChange(Sender: TObject);
    procedure btnChangeMasterClick(Sender: TObject);
    procedure btnRecoveryWordsClick(Sender: TObject);
    procedure btnRecoveryUnlockClick(Sender: TObject);
    procedure btnKeyUnlockClick(Sender: TObject);
    procedure btnSecurityKeysClick(Sender: TObject);
    procedure btnPhoneClick(Sender: TObject);
    procedure btnCopyCodeClick(Sender: TObject);
    procedure btnCopyGenClick(Sender: TObject);
    procedure btnCopyPasswordClick(Sender: TObject);
    procedure btnCopyUserClick(Sender: TObject);
    procedure btnFavoriteClick(Sender: TObject);
    procedure btnFileAddClick(Sender: TObject);
    procedure btnFileRemoveClick(Sender: TObject);
    procedure btnFilesViewClick(Sender: TObject);
    procedure lstFilesKeyDown(Sender: TObject; var Key: word; Shift: TShiftState);
    procedure lstFilesMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: integer);
    procedure btnFirstNewClick(Sender: TObject);
    procedure btnFirstPhoneClick(Sender: TObject);
    procedure btnFirstCopyClick(Sender: TObject);
    procedure btnLeakSiteClick(Sender: TObject);
    procedure pbStrengthPaint(Sender: TObject);
    procedure btnMenuClick(Sender: TObject);
    procedure btnMoreClick(Sender: TObject);
    procedure btnNewPasswordClick(Sender: TObject);
    procedure btnOpenSiteClick(Sender: TObject);
    procedure btnPwGenClick(Sender: TObject);
    procedure btnRevealClick(Sender: TObject);
    procedure btnSaveClick(Sender: TObject);
    procedure btnUnlockClick(Sender: TObject);
    procedure btnUsePasswordClick(Sender: TObject);
    procedure btnKindClick(Sender: TObject);
    procedure btnEmptyTrashClick(Sender: TObject);
    procedure btnPurgeClick(Sender: TObject);
    procedure btnRestoreClick(Sender: TObject);
    procedure grdTrashDblClick(Sender: TObject);
    procedure grdTrashKeyDown(Sender: TObject; var Key: word; Shift: TShiftState);
    procedure grdTrashMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: integer);
    procedure edtFindChange(Sender: TObject);
    procedure btnClearFindClick(Sender: TObject);
    procedure edtFindKeyDown(Sender: TObject; var Key: word; Shift: TShiftState);
    procedure edtMasterKeyPress(Sender: TObject; var Key: char);
    procedure edtPassGenChange(Sender: TObject);
    procedure edtPassGenGetCharAttrs(Sender: TObject; AIndex: integer; const AChar: string; var AColor: TColor; var AStyle: TFontStyles);
    procedure edtSpecialCharsChange(Sender: TObject);
    procedure grdListDrawCell(Sender: TObject; aCol, aRow: integer; aRect: TRect; aState: TGridDrawState);
    procedure grdListKeyDown(Sender: TObject; var Key: word; Shift: TShiftState);
    procedure mnuLogClick(Sender: TObject);
    procedure mnuUpdateClick(Sender: TObject);
    procedure chkUpdatesChange(Sender: TObject);
    procedure UpdaterUpdateFound(Sender: TObject; const NewVersion, Notes: string);
    procedure UpdaterError(Sender: TObject; const Message: string);
    procedure UpdaterRestart(Sender: TObject; var Allow: boolean);
    procedure mnuAboutClick(Sender: TObject);
    procedure mnuAuditClick(Sender: TObject);
    procedure mnuCodesClick(Sender: TObject);
    procedure btnScanCodesClick(Sender: TObject);
    procedure btnFileCodesClick(Sender: TObject);
    procedure btnScanSecretClick(Sender: TObject);
    procedure btnHelpClick(Sender: TObject);
    procedure pbxGlassPaint(Sender: TObject);
    procedure tmrGlassTimer(Sender: TObject);
    procedure grdCodesDrawCell(Sender: TObject; aCol, aRow: integer; aRect: TRect; aState: TGridDrawState);
    procedure mnuChangePageClick(Sender: TObject);
    procedure mnuDeleteClick(Sender: TObject);
    procedure mnuGeneratorClick(Sender: TObject);
    procedure grdMadeDrawCell(Sender: TObject; aCol, aRow: integer; aRect: TRect; aState: TGridDrawState);
    procedure grdMadeKeyDown(Sender: TObject; var Key: word; Shift: TShiftState);
    procedure grdMadeMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: integer);
    procedure grdMadeMouseWheel(Sender: TObject; Shift: TShiftState; WheelDelta: integer; MousePos: TPoint; var Handled: boolean);
    procedure mnuImportClick(Sender: TObject);
    procedure mnuTrayLockClick(Sender: TObject);
    procedure mnuNewLoginClick(Sender: TObject);
    procedure btnAddClick(Sender: TObject);
    procedure mnuQuitClick(Sender: TObject);
    procedure mnuPhoneClick(Sender: TObject);
    procedure mnuSettingsClick(Sender: TObject);
    procedure mnuTrashClick(Sender: TObject);
    procedure mnuTrayOpenClick(Sender: TObject);
    procedure tmrClickTimer(Sender: TObject);
    procedure tmrSettleTimer(Sender: TObject);
    procedure tmrSecondTimer(Sender: TObject);
    procedure chkAutoPopupChange(Sender: TObject);
    procedure chkAutostartClick(Sender: TObject);
    procedure chkAssociateClick(Sender: TObject);
    procedure chkFileMenuClick(Sender: TObject);
    procedure btnCopyURLClick(Sender: TObject);
    procedure edtPasswordMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: integer);
    procedure DragGetText(Sender: TObject; out AText: string);
    procedure GridDblClick(Sender: TObject);
    procedure GridMouseLeave(Sender: TObject);
    procedure GridMouseWheel(Sender: TObject; Shift: TShiftState; WheelDelta: integer; MousePos: TPoint; var Handled: boolean);
    procedure GridMouseMove(Sender: TObject; Shift: TShiftState; X, Y: integer);
    procedure GridMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: integer);
    procedure FormDropFiles(Sender: TObject; const FileNames: array of string);
    procedure FormActivate(Sender: TObject);
    procedure OneCopyParameters(Sender: TObject; Parameters: TStrings; const WorkingDirectory: utf8string; Initial: boolean);
    procedure btnBrowsersClick(Sender: TObject);
    procedure btnQuietSitesClick(Sender: TObject);
    procedure HKNuser(Sender: TObject);
    procedure HKNpass(Sender: TObject);
    procedure HKNnewPass(Sender: TObject);
    procedure HKNtypeNewPass(Sender: TObject);
    procedure LockVault(Sender: TObject);
    // Pressed in its box a hotkey is to be shown there, not to do its work.
    procedure UnRegHotKeys(Sender: TObject);
  private
    FUnlockJob: TVaultOpener;
    FUnlockStale: boolean;   // the screen was locked while it worked
    FStatus: TStatusLine;
    FBlueAt: QWord;          // when to look at the radio again
    FBlueOK: boolean;
    FUnlockShow: TUnlockShow;
    FUnlockPoll: TTimer;
    FVault: TVault;
    FLocked: boolean;
    FLastActivity: QWord;
    FCopied: string;         // what we put on the clipboard, to take it off again
    FCopiedAt: QWord;
    FShown: array of TVaultEntry;
    FKindShown: TKindShown;
    FTrash: array of TVaultEntry;   // as listed, the last one deleted first
    FPicked: array of boolean;      // of those, the chosen ones
    FPickFrom: integer;             // where a range begins
    FFromTrash: boolean;            // the open entry was opened from there
    FEntry: TVaultEntry;     // the entry on the entry screen
    FIsNew: boolean;         // it is not in the vault yet
    FFavorite: boolean;
    FEdited: boolean;
    FFilling: boolean;       // the controls are being filled, not edited
    FGenerateForEntry: boolean;
    FAudit: TAuditItems;
    FCode: TCodeSetup;
    FPageCode: string;     // the key a page showed as a QR code
    FCodes: array of TVaultEntry;   // the ones on the page of codes
    FHasCode: boolean;
    FFoundIn: longword;      // process of the window the assistant was opened for
    FTyper: TLoginTyper;
    FKindFields: array[ekCard..ekPerson] of TKindFields;
    FPopupAt: QWord;         // when the list came up
    FPopupTimes: array[0..3] of QWord;   // the last times it did for a box, the oldest first
    FPopupToldAt: QWord;     // the log need not hear of it before
    FPopupKey: string;       // the box and the state it came up for
    FOffers: TStringList;    // how often it came up on a site, without a click into a box
    FOfferTriedAt: QWord;
    FPressedAt: QWord;       // the mouse button, anywhere
    FBoxLetGo: boolean;      // the mouse was up since the box got the focus
    FBoxAsked: boolean;      // and then clicked the box again: the list is wanted
    FProgram: string;        // the assistant is open for, '' for a browser
    FFoundTitle: string;     // of the window the assistant was opened for
    FFoundWindow: TWindowHandle;
    FWindowTimer: TTimer;
    FLastWindow: TWindowHandle;  // in front at the last look
    FLastTitle: string;      // its title then: some programs set it a moment later
    FWindowOffer: boolean;   // the popup is for a whole window a login was typed into before
    FNotHere: TWindowHandle; // its popup was closed, so it gets none again
    FTypedAt: QWord;         // a password went into a window, against doing it twice
    FHotkeysReady: boolean;
    FNewPassword: string;    // made by the hotkey, waiting to be typed
    FNewPasswordAt: QWord;
    FMadeRow: integer;         // the one the menu is about
    FToast: TToast;
    // opened with the recovery words, waiting for a new master password
    FRecovered: TVault;
    // what the thread of a security key works on
    FKeyLock: TVaultLock;
    FKeyPin: string;
    FKeyIndex: integer;
    FKeySecret: TBytes;
    FBar: TInfoBar;
    FEye: TFileEye;
    FDataDir: string;
    FVaultTaken: boolean;      // another Agneta has this vault open: this one only ends
    FHomeWatch: TTimer;        // looks every half second whether the stick is still in
    FVaultFile: string;
    FPlace: TRect;           // of the window while it is in the tray
    FQuitting: boolean;
    FFrame: TPoint;          // how far below its place a shown window comes out
    FRestoreUntil: QWord;    // the smallest size is held at FPlace till then
    FHoverGrid: TDrawGrid;   // the row and the part of it under the mouse
    FHoverRow: integer;
    FHoverPart: TRowPart;
    FPageThread: TChangePageThread;   // looks for where a password is changed
    FPictures: TSitePictures;
    FWatch: TLoginWatch;
    FSave: TfrmSaveLogin;
    FShelf: TSeenShelf;      // signed in with while the vault was locked
    FAsked: TAskedLately;
    FFromList: boolean;      // unlocking from the list at a box, so the locked page may be out of sight
    FLockedMemory: TLockedMemory;
    FSaveWindow: TWindowHandle;   // of the browser the save window is beside
    FTriedNew: boolean;      // the login in it was typed in to sign in
    FPopup: TfrmLoginPopup;
    FSelected: integer;      // of the password, when the mouse went down on it
    FBrowserCheckAt: QWord;
    FBrowserTold: boolean;
    FField: TLoginField;     // the box the popup is shown for
    FFieldWindow: TWindowHandle;
    FBackTo: TWindowHandle;  // the list goes back there after the unlock; 0 when it need not
    FBackField: TLoginField; // the box it was at
    FBackOffer: boolean;     // it was for the window, not for a box
    FBackSince: QWord;
    FBackSeen: integer;      // how often the list was found there
    FFollowID: string;       // its user name was typed, its password goes next
    FFollowHost: string;
    FFollowUntil: QWord;
    FFilledUntil: QWord;     // focus changes till then are our own
    FFilledUser, FFilledPassword: string;   // and the boxes that were filled
    FQuietSites: TStringList;   // where the list was closed by the user, until the next start
    FDialogs: integer;       // system dialogs open now; the LCL does not count them
    FDropped: string;        // the first file of a drop that was dealt with, and when
    FKeyAsked: boolean;      // the PIN of a plugged-in key was asked since the lock
    FToAdd: TStringArray;    // files from the menu of the file manager, for the vault
    FFileMenu: TFileAssMenu; // that entry in the menu
    FDroppedAt: QWord;
    FLockDue: boolean;       // lock as soon as the open dialog is gone
    FDesktop: TObject;         // tells when nobody sits here anymore
    FPhones: TPeers;           // those this computer knows
    FSending: TSendJob;        // one call at a time, to FSendTo
    FSendTo: TPeer;
    FFromPhone: TBytes;        // the vault of FFromPeer, with changes that are not in this one yet
    FFromPeer: TPeer;
    FSetAside: string;         // the hash of the phone's file that was last set aside unread
    FPhoneMaster: string;      // the master password of FFromPhone, when it is another
    FAsksMaster: boolean;      // and nobody typed it yet
    FKeyChanged: boolean;      // the vault got a new key here, so a phone may still have the one from before
    FPhoneSecret: TBytes;      // what a phone opens the vault with, while that is open
    FSecretOf: TBytes;         // the ID of that phone
    FGoodFile: string;         // SHA-256 of the vault file that was opened or saved
    FDraft: TBytes;            // the vault with changes that could not be saved
    FDraftSeen: string;
    FDraftForFile: boolean;    // kept only as the file was another one
    FUnsaved: boolean;         // the vault in memory is ahead of the file
    FSendStarted: QWord;
    FPhoneWin: TfrmPhoneWin;
    FFilesWin: TfrmFiles;
    // The file the big window shows after the list changes; -1 the first.
    FViewAt: integer;
    // copies given to other programs, taken away at the lock
    FOpenedFiles: TStringList;
    FAppVersion: string;       // of the file beside the program
    FStartedAt: QWord;
    FUpdateShown: boolean;     // the update window was open already
    FPhoneUnlocks: boolean;
    FPhoneSyncs: boolean;
    FAppOffered: boolean;
    FAppJob: TAppJob;
    FAppTo: TPeer;             // gets the app, once no other call is on
    FLog: TVaultLog;
    FLogWin: TfrmLog;
    FSendText: string;         // the revision that is on its way

    procedure ShowPage(APage: TPage);
    {$IFDEF LCLCOCOA}
    procedure MakeAppMenu;
    {$ENDIF}
    procedure ShowLock;
    procedure SessionEnds(Sender: TObject);
    procedure ErrorCame(Sender: TObject; E: Exception);
    procedure UserActive(Sender: TObject; {$IF LCL_FULLVERSION >= 4990000} var Msg: TLMessage {$ELSE} Msg: cardinal {$ENDIF});
    procedure GoBack(Data: PtrInt);

    function TryPassword(const APassword: string; out AMessage: string): boolean;
    procedure UnlockPolled(Sender: TObject);
    function CheckCurrentPassword(const APassword: string; out AMessage: string): boolean;
    function SetMaster(const Password: string): boolean;
    function CheckWords(const Typed: string; out AMessage: string): boolean;
    function NewVaultKey(const Password: string): boolean;
    procedure MakeWords(OldOnesSeen: boolean);
    function KeepPhoneKey: boolean;
    procedure WipePhoneSecret;
    function CheckPhoneMaster(const APassword: string; out AMessage: string): boolean;
    procedure AskPhoneMaster;
    function KeepPhoneFile(const Problem: string): boolean;
    procedure SetPhoneFileAside(Peer: TPeer; const Problem: string);
    procedure LeavePhoneFile(Peer: TPeer; const Data: TBytes; const Problem, Advice: string);
    procedure CheckIsDue;
    procedure ShowUpdateBar;
    procedure OfferUpdate(Data: PtrInt);
    function SaveLock(const Lock: TVaultLock): boolean;
    function SaveVault(const Ready: TBytes = nil): boolean;
    procedure SetVaultPassword(const Password: string);
    function AskNewMaster(out APassword: string): boolean;
    procedure AfterUnlock;
    function DialogOpen: boolean;
    function AttachFiles(const Names: array of string): TStringArray;
    procedure OfferAdding;
    procedure AddWaiting(Data: PtrInt);
    procedure AskAddHere(Data: PtrInt);
    procedure OfferRemoval(const Files: TStringArray);
    function FileMenu: TFileAssMenu;
    procedure KeyAtOnce(Data: PtrInt);
    procedure TakeDrops(Page: TWinControl);
    procedure BoxDropFiles(Sender: TObject; AFiles: TStrings; X, Y: integer);
    procedure BoxDropText(Sender: TObject; const AText: string; X, Y: integer);
    function PickFile(Dialog: TOpenDialog): boolean;
    function Ask(const ATitle, AText: string; Kind: TMsgDlgType; Buttons: array of const): TModalResult;
    procedure LockSoon;
    function UnlockNear(const ARect: TRect; AskPhone: boolean = True): boolean;
    function PhonesThatOpen: TPhones;
    function WaysToUnlock: TPopupRows;
    procedure UseOtherWay(Way: TPopupCommand; const Place: TRect);
    procedure UnlockFrom(Way: TPopupCommand);
    procedure GoBackToBox;
    procedure LetSettle;
    procedure LockSays(const AText: string);
    function PeerReady(Peer: TPeer; out Index: integer): boolean; overload;
    function PeerReady(Peer: TPeer): boolean; overload;
    function PhoneReady: boolean;
    function PickedPeer: TPeer;
    function OutdatedPeer: TPeer;
    function BestPeer: TPeer;
    procedure StartApp(Peer: TPeer);
    function GetPhoneState: string;
    procedure SetPhoneState(const Value: string);
    procedure SendTo(Peer: TPeer; Milliseconds: integer);
    procedure WatchLine(Peer: TPeer);
    procedure KeyWorkAdd(Line: TFidoLine);
    procedure KeyWorkFind(Line: TFidoLine);
    function OpenOneKey(out Line: TFidoLine; out Info: TFidoKeyInfo): boolean;
    function AskKeyPin(Line: TFidoLine; out Pin: string): boolean;
    procedure KeyTrouble(const ATitle, AError: string; AStatus: byte);
    procedure ChangeKeyPinAsked;
    procedure LoadWhatsNew;
    procedure StackLock;
    function TrySecret(const Phone: TPhone; const Secret: TBytes; out AMessage: string): boolean;
    function AskCurrentMaster(out Password: string): boolean;
    function AttachmentFiles: TAttachmentFiles;
    procedure ResetPhones;
    procedure RenamePhone(Sender: TObject);
    function VaultHasPhone: boolean;
    procedure ConnectPhone(Sender: TObject);
    procedure ShowPhoneApp(Sender: TObject);
    procedure ShutOutPhone(Sender: TObject);
    procedure SyncNow(Sender: TObject);
    procedure ShowPhone;
    function StatusText: string;
    procedure PhoneStatus(out Dot: TColor; out Words: string);
    procedure ShowStatus;
    procedure WriteLog(const AText: string);
    procedure OfferApp;
    function CanSendApp: boolean;
    procedure SendAppSoon(Sender: TObject);
    procedure WatchApp;
    procedure StopCalls;
    procedure DropPhoneChanges;
    procedure PhoneWinChecked(Sender: TObject);
    procedure DesktopLeft(Sender: TObject);
    procedure SendSoon(Milliseconds: integer);
    procedure StopSending;
    procedure WatchPhone;
    procedure TakePhoneChanges;
    procedure WatchSending;
    procedure VaultFileChanged(Sender: TObject; const FileName: string; Change: TFileEyeChange);
    procedure BarChanged(Sender: TObject);
    procedure BarAnswer(Sender: TObject; const Key: string; Answer: TModalResult);
    procedure ImportFile(const FileName: string);

    procedure RefreshList;
    procedure ShowKind(Kind: TKindShown);
    procedure KindKey(var Key: word);
    procedure RefreshTrash;
    function PickedCount: integer;
    procedure Pick(First, Last: integer);
    procedure ShowPicked;
    procedure ChangePicked(ForGood: boolean);
    procedure PurgePicked(const ATitle, AButton: string);
    function NothingText: string;
    function IsShown(Entry: TVaultEntry): boolean;
    function FieldsOf(Entry: TVaultEntry): TKindFields;
    procedure CopyField(const AText, What: string; Secret: boolean);
    function HasTrash: boolean;
    function WithoutFolder(const AMessage: string): string;
    function EntryAt(Grid: TDrawGrid; Row: integer): TVaultEntry;
    function Line2Of(Grid: TDrawGrid; Row: integer): string;
    function PartAt(Grid: TDrawGrid; Row, X: integer): TRowPart;
    procedure SetHover(Grid: TDrawGrid; Row: integer; Part: TRowPart);
    procedure CopyUserName(const AName: string);
    procedure VisitSite(const Address: string);
    procedure OpenChangePage(Entry: TVaultEntry);
    procedure ChangePageFound(const Page: TFoundPage; StillToCome: integer);
    procedure OpenVaultFile(const FileName: string);
    procedure ShowMade;
    procedure AskMade(Index: integer; Direct: boolean = False);
    procedure MadeChosen(Sender: TObject);
    procedure UseAlike(Entry: TVaultEntry);
    procedure UseUnsaved;
    function BrowserPlace: TRect;
    procedure LoginFieldMoved(const Field: TLoginField);
    function PopupPicture(const Row: TPopupRow): TGraphic;
    procedure LoginTyped(const Login: TTypedLogin);
    procedure LoginSent(const Login: TTypedLogin);
    procedure HoldSent(const Login: TTypedLogin);
    function OfferSeen(const Login: TTypedLogin): boolean;
    procedure OfferHeld;
    procedure OfferSave(const Login: TTypedLogin; const APassword: string);
    function SaveTyped(const Login: TTypedLogin; const APassword: string): boolean;
    function KeepMade(const APassword: string; const Field: TLoginField): boolean;
    function LeftEntry: boolean;
    procedure OpenEntry(Entry: TVaultEntry; IsNew: boolean);
    procedure ShowFiles;
    procedure RemoveAttachment(Index: integer);
    procedure ViewFiles(Start: integer);
    function FileData(Index: integer): TBytes;
    procedure SaveAttachment(Index: integer);
    procedure OpenAttachment(Index: integer);
    procedure DropOpenedFiles;
    procedure ReadCode;
    procedure ShowCode;
    function StoreEntry(KeepDraft: boolean = False): boolean;
    function LeaveEntry: boolean;
    procedure DropEntry;
    procedure CloseEntry;
    procedure HistoryClick(Sender: TObject);
    procedure ProgramClick(Sender: TObject);
    function MakePassword: string;
    procedure CopySecret(const Secret, What: string);
    procedure ClearCopied;

    procedure RegHotKeys;

    procedure FindLogin;
    function ActiveWindow: TWindowInfo;
    procedure CheckBrowser;
    procedure AskRestart;
    procedure ShowTrayState(const State: string);
    procedure LoginFieldChanged(const Field: TLoginField);
    procedure OfferAt(const Field: TLoginField);
    function PopupKey(const Field: TLoginField): string;
    function PopupTooOften: boolean;
    procedure PopupShown(const Field: TLoginField);
    function OfferStopped(const Field: TLoginField): boolean;
    function CodeRows(const Field: TLoginField): TPopupRows;
    function PageCode(const Field: TLoginField): TPopupRows;
    procedure KeepCode(Entry: TVaultEntry);
    procedure TypeCode(const CodeSetup: string);
    procedure ShowCodes;
    function ScanScreen: TStringArray;
    procedure AddCodes(const Source: string);
    procedure PopupChosen(const Row: TPopupRow);
    procedure WatchWindows(Sender: TObject);
    function WindowClosed(Wnd: TWindowHandle): boolean;
    procedure TypeIntoWindow(Entry: TVaultEntry; AndEnter: boolean);
    procedure PopupDismissed(Sender: TObject);
    function StillInField(const Field: TLoginField): boolean;
    procedure GetIcons;
    procedure IconFound(Sender: TObject);
    procedure IconsDone(Sender: TObject);
    function PictureOf(Entry: TVaultEntry): TGraphic;
    procedure OfferDraft;
    function FileIsOther: boolean;
    function TypingAllowed: boolean;
    procedure TypingStarts(Sender: TObject);
    procedure TypingStopped(const Why: string);
    procedure AskReload;
    procedure FillLogin(Entry: TVaultEntry);
    procedure MakeNew;
    function MakeAnother(Length: integer; Symbols: boolean): string;
    function UseMade(const APassword: string): boolean;
    function FillNew(const New: string): boolean;
    procedure FillSignIn(const UserName, APassword, ID: string);
    procedure PopupOpen(const Row: TPopupRow);
    function PopupPassword(const Row: TPopupRow): string;
    procedure PopupBrowserList(Sender: TObject);
  public
    procedure AfterConstruction; override;
    procedure NavigateTo(Entry: TVaultEntry);
    // Offers the login in this program from now on.
    procedure RememberProgram(Entry: TVaultEntry);
    // Types its password into the window the assistant was opened for.
    procedure TypeChosen(Entry: TVaultEntry);
    property Vault: TVault read FVault;
    property Locked: boolean read FLocked;
  published
    // Kept with the settings of the window.

    // The lock page offers the phone.
    property PhoneUnlocks: boolean read FPhoneUnlocks write FPhoneUnlocks;
    // The vault on the phone is kept the same as the one here.
    property PhoneSyncs: boolean read FPhoneSyncs write FPhoneSyncs;
    // What is remembered about each phone, see TPeers.State.
    property PhoneState: string read GetPhoneState write SetPhoneState;
  end;

var
  frmMain: TfrmMain;

implementation

uses
  {$IFDEF UNIX}BaseUnix,{$ENDIF}
  frmphoneu, frmphoneappu, ApkVersion, BlueLink, SessionWatch, DateUtils, CoreProcs, LastPassImport, LastPassNotes, VaultExport, frmexportu,
  frmaboutu, frmautoinputu, frmnewmasterpasswordu, frmpasswordinputu, frmquestionu, frmRecoveryWordsU, RecoveryWords, KeyVault, frmtouchkeyu, frmkeypinu,
  sitematch, DiagLog, frmleaksu, ApplePages, ListStyle, StrengthBar, LeakLookup, BrowserPopup, codescan, hourglass, frmhelpu, browsersetup,
  autostart, IniFiles, LazFileUtils, LazUTF8, WindowPlace, ProgramHome, LoginChoice, NewCodes{$IFDEF LCLCOCOA}, CocoaConfig{$ENDIF};

  {$R *.lfm}

const
  // what the menu of a generated password does, besides the numbers of entries
  mtCopy = -1;
  mtNewLogin = -2;
  mtRemove = -3;
  MinFormWidth = 340;
  MinFormHeight = 520;
  NewPasswordSeconds = 90;
  // in the place of an ID, for the login in the save window
  UnsavedID = 'unsaved';
  SyncMinutes = 10;   // the phone cannot call, so it is asked for changes this often

  { The window }

// The notes the phone app shows too; Houston shows them after an update when
// the release has none of its own. The first line is the version.
procedure TfrmMain.LoadWhatsNew;
var
  Stream: TResourceStream;
begin
  try
    Stream := TResourceStream.Create(HINSTANCE, 'WHATSNEW', RT_RCDATA);
    try
      Updater.WhatsNew.LoadFromStream(Stream, TEncoding.UTF8);
    finally
      Stream.Free;
    end;
    if Updater.WhatsNew.Count > 0 then
      Updater.WhatsNew.Delete(0);
  except
    Updater.WhatsNew.Clear;
  end;
end;

procedure TfrmMain.FormCreate(Sender: TObject);
var
  Kind: TEntryKind;
begin
  // The vault and the settings travel with the program, not with the
  // directory it was started from: in folders beside it.
  FDataDir := VaultFolder;
  FViewAt := -1;
  HoustonProgramFile := ProgramFile;
  // a second copy only hands over its command line and ends
  if Bystander then
  begin
    XMLPropStorage.Active := False;
    Visible := False;
    Exit;
  end;
  if FindCmdLineSwitch('tray', ['-'], True) or (ParamStr(1) = TrayOption) then
    Visible := False;
  FVaultFile := FDataDir + 'vault.agneta';
  ForceDirectories(FDataDir);
  // two copies of Agneta on one vault would each save over the other
  if not HoldVaultFolder then
  begin
    // the other one is in the tray; a question here would let its timers run
    // on a window that was never set up
    FVaultTaken := True;
    XMLPropStorage.Active := False;
    Visible := False;
    Application.ShowMainForm := False;
    Application.Terminate;
    Exit;
  end;
  ForceDirectories(ExtractFilePath(LogFile));
  ForceDirectories(ExtractFilePath(SettingsFile));
  DiagStart(LogFile);
  Application.OnException := @ErrorCame;
  Diag(ProgramText + ' started.');
  FStartedAt := GetTickCount64;
  // there to read while the vault is locked too
  Caption := ProgramText;
  // copies a run that ended without its lock left behind
  DropOpenedFiles;
  LoadWhatsNew;
  // an empty or broken file goes aside, and the defaults are used
  if SetAsideIfBroken(SettingsFile) then
    Diag('The settings file could not be read. It was set aside, and the defaults are used.');
  XMLPropStorage.FileName := SettingsFile;
  // pulling the stick out ends Agneta
  if RunsFromStick then
  begin
    FHomeWatch := TTimer.Create(Self);
    FHomeWatch.Interval := 500;
    FHomeWatch.OnTimer := @HomeWatchTimer;
  end;
  {$IFDEF LCLCOCOA}
  MakeAppMenu;
  {$ENDIF}
  FPhoneUnlocks := True;
  FPhoneSyncs := True;
  LoadIcons(imlIcons);
  imgLock.Picture.LoadFromResourceName(HINSTANCE, 'UI_APP');
  imgTrashEmpty.Picture.LoadFromResourceName(HINSTANCE, 'UI_TRASH_WREN');
  ShowTrayState('LOCKED');
  TrayIcon1.Visible := True;

  FVault := TVault.Create(FVaultFile);
  FPhones := TPeers.Create(ExtractFilePath(FVaultFile));
  FUnlockShow := TUnlockShow.Create(Self);
  FUnlockShow.Visible := False;
  FUnlockShow.Height := Scale96ToForm(84);
  FUnlockShow.Top := btnUnlock.Top + btnUnlock.Height;
  FUnlockShow.BorderSpacing.Top := Scale96ToForm(10);
  FUnlockShow.BorderSpacing.Left := btnUnlock.BorderSpacing.Left;
  FUnlockShow.BorderSpacing.Right := btnUnlock.BorderSpacing.Right;
  FUnlockShow.BorderSpacing.Around := btnUnlock.BorderSpacing.Around;
  FUnlockShow.Align := alTop;
  FUnlockShow.Parent := pgLock;
  FStatus := TStatusLine.Create(barStatus);
  FUnlockPoll := TTimer.Create(Self);
  FUnlockPoll.Enabled := False;
  FUnlockPoll.Interval := 50;
  FUnlockPoll.OnTimer := @UnlockPolled;
  FLog := TVaultLog.Create(ChangeFileExt(FVaultFile, '.log'));
  WriteLog(ProgramText + ' started.');
  FLocked := True;
  EnsureWindowManager;
  FToast := TToast.Create(Self);
  for Kind in [ekCard, ekPerson] do
  begin
    FKindFields[Kind] := TKindFields.CreateFor(scrEntry, Kind, imlIcons);
    FKindFields[Kind].BorderSpacing.Left := pnlName.BorderSpacing.Left;
    FKindFields[Kind].BorderSpacing.Right := pnlName.BorderSpacing.Right;
    FKindFields[Kind].BorderSpacing.Top := pnlName.BorderSpacing.Top;
    FKindFields[Kind].TabOrder := pnlName.TabOrder + 1;
    FKindFields[Kind].OnCopy := @CopyField;
    FKindFields[Kind].OnEdited := @EntryEdited;
  end;
  TrimEdits(Self);
  FTyper := TLoginTyper.Create;
  FTyper.MayType := @TypingAllowed;
  FTyper.OnTyping := @TypingStarts;
  FTyper.OnStopped := @TypingStopped;
  FBar := TInfoBar.Create(Self);
  FBar.Edge := ieBottom;   // the header keeps its buttons
  FBar.MaxVisible := 2;
  FBar.OnAnswer := @BarAnswer;
  FBar.OnChange := @BarChanged;
  FEye := TFileEye.Create(Self);
  FEye.Path := FVault.FileName;
  FEye.OnChange := @VaultFileChanged;
  FEye.Enabled := True;
  Application.AddOnUserInputHandler(@UserActive);
  Application.AddOnEndSessionHandler(@SessionEnds);
  FDesktop := TSessionWatch.Create(@DesktopLeft);
  FQuietSites := TStringList.Create;
  FOffers := TStringList.Create;
  FShelf := TSeenShelf.Create;
  FAsked := TAskedLately.Create;
  FLockedMemory := TLockedMemory.Create;
  FPictures := TSitePictures.Create;
  FPictures.OnFound := @IconFound;
  FPictures.OnDone := @IconsDone;
  FPopup := TfrmLoginPopup.Create(Self);
  FSave := TfrmSaveLogin.Create(Self);
  FSave.OnSave := @SaveTyped;
  FSave.OnNever := @PopupDismissed;
  FSave.OnPlace := @BrowserPlace;
  FSave.OnMake := @MakeAnother;
  FSave.OnUse := @UseMade;
  FPopup.OnChoose := @PopupChosen;
  // a window in front is only looked at when it is another one than before
  FWindowTimer := TTimer.Create(Self);
  FWindowTimer.Interval := 300;
  FWindowTimer.OnTimer := @WatchWindows;
  FPopup.OnDismiss := @PopupDismissed;
  FPopup.OnOpen := @PopupOpen;
  FPopup.Images := imlIcons;
  FPopup.OnPassword := @PopupPassword;
  FPopup.OnPicture := @PopupPicture;
  {$IFNDEF WINDOWS}
  // Escape there closes lists of the page too, as the one of recipients, and
  // lets a window of ours take the front. The browser's list is below the box,
  // and this one beside it.
  FPopup.OnBrowserList := @PopupBrowserList;
  {$ENDIF}
  {$IFNDEF LINUX}
  // only there a browser needs setting up
  btnBrowsers.Visible := False;
  {$ENDIF}
  chkLockWithPhone.Visible := PhoneCanConnect;
  {$IFDEF LINUX}
  TakeDrops(pgEntry);
  {$ENDIF}
  ShowLock;
end;

procedure TfrmMain.FormDestroy(Sender: TObject);
begin
  if Bystander then
    Exit;
  Application.RemoveOnUserInputHandler(@UserActive);
  Application.RemoveAsyncCalls(Self);
  if FUnlockJob <> nil then
  begin
    FUnlockJob.WaitFor;
    FreeAndNil(FUnlockJob);
  end;
  if FPageThread <> nil then
    FPageThread.Forget;
  DropOpenedFiles;
  FPictures.Stop;
  if FPictures.Unsaved and not FLocked and not FUnsaved then
  try
    FVault.Save;
  except
    on Exception do ;   // the icons are asked for again
  end;
  FreeAndNil(FPictures);
  FreeAndNil(FDesktop);
  StopCalls;
  FreeAndNil(FPhones);
  FreeAndNil(FWatch);
  FreeAndNil(FTyper);
  FQuietSites.Free;
  FOffers.Free;
  FShelf.Free;
  FAsked.Free;
  FLockedMemory.Free;
  ClearCopied;
  UnRegHotKeys(nil);
  if FIsNew then
    FEntry.Free;
  FVault.Free;
  WriteLog('Agneta ended.');
  FLog.Free;
end;

// The window has a place of its own on each computer.
// The folder may have gone while Agneta ran; the file is written after this.
procedure TfrmMain.XMLPropStorageSavingProperties(Sender: TObject);
begin
  ForceDirectories(ExtractFilePath(SettingsFile));
end;

procedure TfrmMain.XMLPropStorageSaveProperties(Sender: TObject);
begin
  SavePlace(Self, ComputerFile);
end;

// The LCL scales the form to the screen only here, after it was first shown.
procedure TfrmMain.AfterConstruction;
begin
  inherited AfterConstruction;
  FitOnScreen(Self, not FileExists(ComputerFile));
end;

// The stick with the vault was pulled out. Nothing can be saved there now,
// so the clipboard is cleared and Agneta ends at once.
procedure TfrmMain.HomeWatchTimer(Sender: TObject);
begin
  if not HomeGone then
    Exit;
  FHomeWatch.Enabled := False;
  try
    ClearCopied;
  except
  end;
  EndAtOnce;
end;

procedure TfrmMain.XMLPropStorageRestoreProperties(Sender: TObject);
begin
  if XMLPropStorage.Active and FileExists(ComputerFile) then
  begin
    Position := poDesigned;
    RestorePlace(Self, ComputerFile);
  end;
  if Bystander then
    Exit;
  FHotkeysReady := True;
  chkUpdatesChange(nil);
  // Houston asks right after this, each time Agneta starts
  CheckIsDue;
  // the entry in the file manager's menu follows the program, as a stick may be
  // somewhere else today
  if FileMenu.GetStatus = fasPartiallyRegistered then
    FileMenu.Install;
  if FLocked then
    ShowLock;
  RegHotKeys;
  chkAutoPopupChange(nil);
end;

procedure TfrmMain.ShowPage(APage: TPage);
{$IFDEF DARWIN}
var
  I: integer;
{$ENDIF}
begin
  Screens.PageIndex := APage.PageIndex;
  {$IFDEF DARWIN}
  // what changed while the page was hidden is not drawn again otherwise
  for I := 0 to APage.ControlCount - 1 do
    APage.Controls[I].Invalidate;
  {$ENDIF}
end;

procedure TfrmMain.UserActive(Sender: TObject; {$IF LCL_FULLVERSION >= 4990000} var Msg: TLMessage {$ELSE} Msg: cardinal {$ENDIF});
begin
  FLastActivity := GetTickCount64;
  {$IF LCL_FULLVERSION >= 4990000}
  // the back button of the mouse, wherever the pointer is in this window
  if (Msg.msg = LM_XBUTTONUP) and (Msg.wParam and MK_XBUTTON1 <> 0) and (Sender is TControl) and (GetParentForm(TControl(Sender)) = Self) then
    Application.QueueAsyncCall(@GoBack, 0);
  {$ENDIF}
end;

// Once the click is over, as the page it was on goes away.
procedure TfrmMain.GoBack(Data: PtrInt);
begin
  if not FLocked and not FLockDue and not DialogOpen and (Screens.PageIndex <> pgList.PageIndex) then
    btnBackClick(nil);
end;

procedure TfrmMain.FormKeyDown(Sender: TObject; var Key: word; Shift: TShiftState);
begin
  if FLocked or FLockDue then
    Exit;
  if (Shift = []) and (ActiveControl <> nil) and (ActiveControl.Parent = pnlKinds) then
    KindKey(Key);
  if (Key = VK_ESCAPE) and (Screens.PageIndex <> pgList.PageIndex) then
  begin
    Key := 0;
    btnBackClick(nil);
  end
  else if (Key = VK_F) and (Shift = [ssCtrl]) then
  begin
    Key := 0;
    if not LeftEntry then
      Exit;
    ShowPage(pgList);
    edtFind.SetFocus;
    edtFind.SelectAll;
  end
  else if (Key = VK_S) and (Shift = [ssCtrl]) and (Screens.PageIndex = pgEntry.PageIndex) then
  begin
    Key := 0;
    btnSaveClick(nil);
  end
  else if (Key = VK_L) and (Shift = [ssCtrl]) then
  begin
    Key := 0;
    LockVault(nil);
  end;
end;

procedure TfrmMain.FormCloseQuery(Sender: TObject; var CanClose: boolean);
begin
  if Bystander then
    Exit;
  if not FLocked and not LeaveEntry then
    CanClose := False
  else if chkKeepInTray.Checked and not FQuitting then
  begin
    CanClose := False;
    FPlace := BoundsRect;
    FPlace.Offset(-FFrame.X, -FFrame.Y);
    if FPhoneWin <> nil then
      FPhoneWin.Hide;
    Hide;
  end;
  FQuitting := False;
end;

// The session is ending; hiding in the tray would hold that up.
procedure TfrmMain.SessionEnds(Sender: TObject);
begin
  FQuitting := True;
end;

// The same window as always, and a line in the log to find the fault by.
procedure TfrmMain.ErrorCame(Sender: TObject; E: Exception);
begin
  DiagError(E);
  Application.ShowException(E);
end;

procedure TfrmMain.btnBackClick(Sender: TObject);
begin
  if Screens.PageIndex = pgEntry.PageIndex then
  begin
    if LeaveEntry then
      CloseEntry;
  end
  else if (Screens.PageIndex = pgGenerate.PageIndex) and FGenerateForEntry then
    ShowPage(pgEntry)
  else
    CloseEntry;
end;

procedure TfrmMain.LockSoon;
begin
  if not DialogOpen then
  begin
    LockVault(nil);
    Exit;
  end;
  // out of sight now, locked once the dialog is gone
  if not FLockDue then
    ShowLock;
  FLockDue := True;
  if (Application.ModalLevel > 0) and (Screen.ActiveCustomForm <> nil) and (fsModal in Screen.ActiveCustomForm.FormState) then
    Screen.ActiveCustomForm.ModalResult := mrCancel;
end;

procedure TfrmMain.tmrSecondTimer(Sender: TObject);
var
  Tick: QWord;
begin
  if (FRestoreUntil > 0) and (GetTickCount64 > FRestoreUntil) then
  begin
    FRestoreUntil := 0;
    // the title bar goes on top of it; counted once, it stays put after that
    FFrame := Point(Left - FPlace.Left, Top - FPlace.Top);
    Constraints.MinWidth := Scale96ToForm(MinFormWidth);
    Constraints.MinHeight := Scale96ToForm(MinFormHeight);
  end;
  Tick := GetTickCount64;
  // not every program reports that its window lost the focus
  if FPopup.Visible and (WindowNow <> FFieldWindow) then
    FPopup.Hide;
  if not FLocked then
  begin
    if FLockDue or ((seLockAfter.Value > 0) and (Tick - FLastActivity >= QWord(seLockAfter.Value) * 60000)) then
      LockSoon
    else if FHasCode and (Screens.PageIndex = pgEntry.PageIndex) then
      ShowCode
    else if Screens.PageIndex = pgCodes.PageIndex then
      grdCodes.Invalidate;
  end;
  if not FLocked and chkAutoPopup.Checked and not DialogOpen and (Tick >= FBrowserCheckAt) then
    CheckBrowser;
  // also lets go of those that waited too long
  if (FShelf.Count(Tick) > 0) and not FLocked and not FLockDue and not DialogOpen and not FSave.Visible then
    OfferHeld;
  if (FCopied <> '') and (Tick - FCopiedAt >= QWord(seClipSeconds.Value) * 1000) then
    ClearCopied;
  if (FNewPassword <> '') and (Tick - FNewPasswordAt >= NewPasswordSeconds * 1000) then
    FNewPassword := '';
  WatchSending;
  WatchPhone;
  if (FPhoneWin <> nil) and FPhoneWin.Visible then
    ShowPhone;
  ShowStatus;
end;

// The left part of the status bar: the phone, with a color for how it is.
procedure TfrmMain.PhoneStatus(out Dot: TColor; out Words: string);
var
  Near: string;
  I, NearCount: integer;
begin
  Dot := DotNone;
  Words := '';
  if FPhones.Count = 0 then
    Exit;
  if GetTickCount64 >= FBlueAt then
  begin
    FBlueOK := BluetoothWorks;
    FBlueAt := GetTickCount64 + 30000;
  end;
  Near := '';
  NearCount := 0;
  for I := 0 to FPhones.Count - 1 do
    if FPhones[I].IsNear then
    begin
      Near := Near + BoolToStr(Near = '', '', ', ') + FPhones[I].Phone.Name;
      Inc(NearCount);
    end;
  if not FBlueOK then
  begin
    Dot := DotOff;
    Words := 'No Bluetooth: it is off, or missing';
  end
  else if FAppJob <> nil then
  begin
    Dot := DotBusy;
    Words := 'Sending the app to ' + FAppJob.Phone.Name;
    if FAppJob.Percent > 0 then
      Words := Words + Format(', %d%%', [FAppJob.Percent]);
  end
  else if FSending <> nil then
  begin
    Dot := DotBusy;
    Words := FSending.FilesText(FSending.Phone.Name);
    if Words = '' then
      Words := 'Syncing with ' + FSending.Phone.Name;
  end
  else if NearCount > 0 then
  begin
    Dot := DotHere;
    Words := Near + BoolToStr(NearCount = 1, ' is connected', ' are connected');
  end
  else
  begin
    Dot := DotAway;
    if FPhones.Count > 1 then
      Words := 'No phone is in reach'
    else if FPhones[0]. Near <> nil then
      Words := FPhones[0].Phone.Name + ' is not in reach'
    else
      Words := FPhones[0].Phone.Name;
  end;
end;

procedure TfrmMain.ShowStatus;
var
  Dot: TColor;
  OnPhone: string;
begin
  PhoneStatus(Dot, OnPhone);
  FStatus.Update(Dot, FPhones.AnyNear or ((FSending <> nil) and FSending.Connected) or ((FAppJob <> nil) and FAppJob.Connected),
    OnPhone, StatusText);
end;

procedure TfrmMain.mnuTrayOpenClick(Sender: TObject);
begin
  if not Visible then
  begin
    // GTK shows a hidden window again at its smallest size, so that is the
    // size it had, for a moment
    if FPlace.IsEmpty then
      FPlace := BoundsRect;
    Position := poDesigned;
    FRestoreUntil := GetTickCount64 + 700;
    Constraints.MinWidth := FPlace.Width;
    Constraints.MinHeight := FPlace.Height;
    BoundsRect := FPlace;
    Show;
  end;
  if WindowState = wsMinimized then
    WindowState := wsNormal;
  Application.BringToFront;
  BringToFront;
end;

{$IFDEF LCLCOCOA}
// The menu a Mac shows in the bar at the top, with Command-Q to quit.
procedure TfrmMain.MakeAppMenu;
var
  Bar: TMainMenu;
  AppItem: TMenuItem;

  procedure Add(const ACaption: string; AShortCut: TShortCut; AOnClick: TNotifyEvent);
  var
    Item: TMenuItem;
  begin
    Item := TMenuItem.Create(Bar);
    Item.Caption := ACaption;
    Item.ShortCut := AShortCut;
    Item.OnClick := AOnClick;
    AppItem.Add(Item);
  end;

begin
  // the Quit the LCL adds asks the window to close, which only hides it
  CocoaConfigMenu.appMenu.dontAutoCreateItems := True;
  Bar := TMainMenu.Create(Self);
  AppItem := TMenuItem.Create(Bar);
  AppItem.Caption := #$EF#$A3#$BF;   // the Apple logo marks the menu of the program
  Bar.Items.Add(AppItem);
  Add('About Agneta', 0, @mnuAboutClick);
  Add('-', 0, nil);
  Add('Settings...', ShortCut(VK_OEM_COMMA, [ssMeta]), @mnuSettingsClick);
  Add('-', 0, nil);
  Add('Quit Agneta', ShortCut(VK_Q, [ssMeta]), @mnuQuitClick);
  Menu := Bar;
end;
{$ENDIF}

procedure TfrmMain.mnuQuitClick(Sender: TObject);
begin
  FQuitting := True;
  Close;
end;

procedure TfrmMain.btnMenuClick(Sender: TObject);
var
  P: TPoint;
begin
  mnuTrash.ImageIndex := IfThen(HasTrash, icTrashFull, icTrashEmpty);
  P := btnMenu.ClientToScreen(Point(0, btnMenu.Height));
  mnuMain.PopUp(P.X, P.Y);
end;

function TfrmMain.StatusText: string;
var
  Peer: TPeer;
begin
  // before the first vault there is nothing to be locked
  if FLocked then
    Exit(BoolToStr(FileExists(FVault.FileName), 'Locked', ProgramText + ' · no vault yet'));
  Result := FVault.RevisionText;
  if FUnsaved then
    Result := Result + ' · not saved';
  if not FPhoneSyncs or (FAppJob <> nil) or (FSending <> nil) then
    Exit
  else if FFromPhone <> nil then
    Result := Result + ' · changes from the phone are waiting'
  else
  begin
    Peer := BestPeer;
    if Peer = nil then
      Exit;
    if Peer.Note <> '' then
      Result := Result + ' · phone not in sync'
    else if (Peer.Has <> '') and (Peer.Has <> FVault.RevisionText) then
      Result := Result + ' · not on the phone yet'
    else if Peer.LastSync > 0 then
      Result := Result + ' · synced ' + TimeAgo(Peer.LastSync, Now);
  end;
end;

// The phone that is closest to being in sync: one that is away for a week is
// no trouble while another one has everything.
function TfrmMain.BestPeer: TPeer;
var
  I: integer;
begin
  Result := nil;
  for I := 0 to FPhones.Count - 1 do
    if (Result = nil) or ((Result.Note <> '') and (FPhones[I].Note = '')) or (((Result.Note <> '') = (FPhones[I].Note <> '')) and
      (FPhones[I].LastSync > Result.LastSync)) then
      Result := FPhones[I];
end;

procedure TfrmMain.WriteLog(const AText: string);
begin
  FLog.Add(AText);
  if (FLogWin <> nil) and FLogWin.Visible then
    FLogWin.pgLog.LoadHTML(FLog.Page);
end;

procedure TfrmMain.mnuLogClick(Sender: TObject);
begin
  if FLocked then
    Exit;
  if FLogWin = nil then
  begin
    FLogWin := TfrmLog.Create(Self);
    FLogWin.PopupMode := pmExplicit;
    FLogWin.PopupParent := Self;
  end;
  FLogWin.pgLog.LoadHTML(FLog.Page);
  FLogWin.Show;
end;

procedure TfrmMain.chkUpdatesChange(Sender: TObject);
begin
  HoustonLink.Offline := not chkUpdates.Checked;
end;

// Houston asks every six hours, however often Agneta starts, and counts a try
// that failed. Without the time of the last one it asks at the next chance.
procedure TfrmMain.CheckIsDue;
var
  Ini: TIniFile;
begin
  try
    if not FileExists(HoustonLink.EffectiveStateFile) then
      Exit;
    Ini := TIniFile.Create(HoustonLink.EffectiveStateFile);
    try
      Ini.DeleteKey('updater', 'checked_at');
    finally
      Ini.Free;
    end;
  except
    // a check less is no reason to stop
    on E: Exception do
      DiagError(E);
  end;
end;

// No network yet, as when the computer has just started: tried again in ten
// minutes, not in six hours.
procedure TfrmMain.UpdaterError(Sender: TObject; const Message: string);
begin
  CheckIsDue;
end;

procedure TfrmMain.mnuUpdateClick(Sender: TObject);
begin
  FBar.Hide('update');
  FUpdateShown := True;
  // asked for by hand it goes out either way
  HoustonLink.Offline := False;
  try
    Updater.Execute;
  finally
    chkUpdatesChange(nil);
  end;
  // not now is not never
  if Updater.UpdateAvailable and not Application.Terminated then
    ShowUpdateBar;
end;

procedure TfrmMain.UpdaterUpdateFound(Sender: TObject; const NewVersion, Notes: string);
begin
  ShowUpdateBar;
  if not FUpdateShown then
    Application.QueueAsyncCall(@OfferUpdate, 0);
end;

procedure TfrmMain.ShowUpdateBar;
begin
  FBar.ShowQuestion(Format('Agneta %s is available.', [Updater.Release.Version]), mtInformation, [mrYes, 'Update...'], 'update');
end;

procedure TfrmMain.OfferUpdate(Data: PtrInt);
var
  Away: boolean;
begin
  if FUpdateShown or Application.Terminated then
    Exit;
  Away := not Visible or (WindowState = wsMinimized);
  {$IFDEF WINDOWS}
  // minimized there, the window is hidden, and WindowState does not tell
  Away := Away or not IsWindowVisible(Handle);
  {$ENDIF}
  // the strip is not seen while the window is away
  if Away then
  begin
    TrayIcon1.BalloonTitle := Format('Agneta %s is available', [Updater.Release.Version]);
    TrayIcon1.BalloonHint := 'Open Agneta and click Update.';
    TrayIcon1.ShowBalloonHint;
  end
  // right after the start nobody is in the middle of anything
  else if not DialogOpen and (GetTickCount64 - FStartedAt < 60000) then
    mnuUpdateClick(nil);
end;

procedure TfrmMain.UpdaterRestart(Sender: TObject; var Allow: boolean);
begin
  Allow := FLocked or LeaveEntry;
end;

procedure TfrmMain.mnuAboutClick(Sender: TObject);
begin
  frmAbout.Show;
end;

{ Lock and unlock }

// Showing a hidden control at the top can put it before the others; this
// gives them back their order.
procedure TfrmMain.StackLock;
var
  Order: array of TControl;
  I: integer;
begin
  Order := [imgLock, lblLockTitle, lblLockInfo, edtMaster, btnUnlock, btnPhone, btnKeyUnlock, btnRecoveryUnlock, btnFirstNew, btnFirstPhone,
    btnFirstCopy, lblFirstNote, btnFirstUpdate, btnFirstQuit];
  pgLock.DisableAlign;
  try
    for I := 0 to High(Order) do
      Order[I].Top := 1000 + I * 100;
  finally
    pgLock.EnableAlign;
  end;
end;

procedure TfrmMain.ShowLock;
var
  HasVault: boolean;

  function HasWordsInFile: boolean;
  begin
    try
      Result := RecoveryKeyIndex(FVault.LockInFile) >= 0;
    except
      on Exception do Result := False;
    end;
  end;

  function HasKeysInFile: boolean;
  begin
    try
      Result := SecurityKeyCount(FVault.LockInFile) > 0;
    except
      on Exception do Result := False;
    end;
  end;

begin
  HasVault := FileExists(FVault.FileName);
  // GTK 3 goes on showing a button that is hidden before the window is up, so
  // it waits for the settings
  btnPhone.Visible := FHotkeysReady and HasVault and FPhoneUnlocks and PhoneReady;
  edtMaster.Visible := HasVault;
  btnUnlock.Visible := HasVault;
  btnRecoveryUnlock.Visible := FHotkeysReady and HasVault and HasWordsInFile;
  btnKeyUnlock.Visible := FHotkeysReady and HasVault and HasKeysInFile;
  btnFirstNew.Visible := not HasVault;
  btnFirstPhone.Visible := not HasVault and PhoneCanConnect;
  btnFirstCopy.Visible := not HasVault;
  lblFirstNote.Visible := not HasVault;
  btnFirstUpdate.Visible := not HasVault;
  btnFirstQuit.Visible := not HasVault;
  StackLock;
  edtMaster.Text := '';
  if HasVault then
    lblLockInfo.Caption := 'The vault is locked. Type your master password.' + BoolToStr(ExtractFilePath(FVaultFile) = FDataDir, '', LineEnding + FVaultFile)
  else
    lblLockInfo.Caption := 'Agneta keeps your passwords in one locked file, the vault. This computer has none yet. How do you want to start?';
  ShowPage(pgLock);
  if HasVault and CanFocus then
    ActiveControl := edtMaster;
end;

procedure TfrmMain.edtMasterKeyPress(Sender: TObject; var Key: char);
begin
  if Key = #13 then
  begin
    Key := #0;
    btnUnlockClick(nil);
  end;
end;

procedure TfrmMain.btnUnlockClick(Sender: TObject);
begin
  if (edtMaster.Text = '') or (FUnlockJob <> nil) then
    Exit;
  if not FileExists(FVault.FileName) then
  begin
    lblLockInfo.Caption := 'There is no vault yet. Open Agneta to make one.';
    Exit;
  end;
  edtMaster.Enabled := False;
  btnUnlock.Enabled := False;
  lblLockInfo.Caption := 'Making the key from your password. It is slow on purpose, against guessing.';
  FUnlockStale := False;
  FUnlockJob := TVaultOpener.Create(FVault.FileName, edtMaster.Text);
  FUnlockShow.Start;
  FUnlockPoll.Enabled := True;
end;

procedure TfrmMain.UnlockPolled(Sender: TObject);
var
  Job: TVaultOpener;
begin
  if (FUnlockJob = nil) or not FUnlockJob.Finished then
    Exit;
  FUnlockPoll.Enabled := False;
  Job := FUnlockJob;
  FUnlockJob := nil;
  try
    Job.WaitFor;
    FUnlockShow.Stop;
    edtMaster.Enabled := True;
    btnUnlock.Enabled := True;
    // opened another way meanwhile: that stays
    if not FLocked then
      Exit;
    // the screen was locked meanwhile, or the file is another one now
    if FUnlockStale or not SameFileName(Job.FileName, FVault.FileName) or ((Job.Error = '') and (Sha256Hex(ReadFileBytes(FVault.FileName)) <> Job.Vault.Seen)) then
    begin
      ShowLock;
      if not FUnlockStale then
        lblLockInfo.Caption := 'The vault file changed while it was opening. Type the master password again.';
      Exit;
    end;
    if Job.Error = '' then
    begin
      FVault.TakeFrom(Job.Vault);
      WriteLog('Unlocked with the master password.');
      Diag('Unlocked with the master password.');
      AfterUnlock;
      Exit;
    end;
    if Job.Wrong then
      WriteLog('A wrong master password was typed.');
    lblLockInfo.Caption := Job.Error;
    if Job.Wrong then
      lblLockInfo.Caption := lblLockInfo.Caption + LineEnding + LineEnding + 'Forgot it? Agneta has no reset, so nobody else can open the vault either. ' +
        'Try the ways you usually type it. A phone connected to this computer still unlocks it.' + BoolToStr(btnRecoveryUnlock.Visible, ' So do your recovery words.', '');
    edtMaster.SelectAll;
    edtMaster.SetFocus;
  finally
    Job.Free;
  end;
end;

function TfrmMain.TryPassword(const APassword: string; out AMessage: string): boolean;
begin
  Result := False;
  AMessage := '';
  if not FileExists(FVault.FileName) then
  begin
    AMessage := 'There is no vault yet. Open Agneta to make one.';
    Exit;
  end;
  Screen.Cursor := crHourGlass;
  try
    try
      FVault.Load(APassword);
      Result := True;
      WriteLog('Unlocked with the master password.');
      Diag('Unlocked with the master password.');
    except
      on E: EVaultLocked do
      begin
        AMessage := E.Message;
        WriteLog('A wrong master password was typed.');
      end;
      on E: Exception do
        AMessage := E.Message;
    end;
  finally
    Screen.Cursor := crDefault;
  end;
end;

function TfrmMain.CheckCurrentPassword(const APassword: string; out AMessage: string): boolean;
begin
  AMessage := '';
  Screen.Cursor := crHourGlass;
  Result := FVault.IsPassword(APassword);
  Screen.Cursor := crDefault;
  if Result then
    Exit;
  AMessage := 'That is not the current master password.';
  WriteLog('A wrong master password was typed.');
end;

procedure TfrmMain.AfterUnlock;
var
  I: integer;
begin
  FLocked := False;
  FLog.Open(FVault.Lock.DataKey);
  // the window in front is looked at again, now for its logins
  FLastWindow := 0;
  if FPopup.Visible then
  begin
    // the ways to unlock are of no use now
    FPopup.Hide;
    tmrSettle.Enabled := True;
  end;
  ShowTrayState('UNLOCKED');
  FLastActivity := GetTickCount64;
  edtMaster.Text := '';
  edtFind.Text := '';
  ShowKind(ksAll);
  ShowPage(pgList);
  if KeepPhoneKey then
    if SaveVault then
      FToast.Show('All set. The phone opens Agneta on this computer too.');
  if FVault.IsOldFormat then
    if SaveVault then
      FToast.Show('Vault converted to the new format. The old file is in the backups folder (Settings, Open the backups folder).');
  FGoodFile := FVault.Seen;
  FUnsaved := False;
  SendSoon(3000);
  for I := 0 to FPhones.Count - 1 do
    FPhones[I].NearAt := GetTickCount64;
  if FDraft <> nil then
    OfferDraft;
  OfferAdding;
  // the logins that were held meanwhile are asked about by the timer
  FLockedMemory.Clear;
  FPictures.Clear;
  GetIcons;
end;

// The file on disk is not the one that was loaded or saved last.
function TfrmMain.FileIsOther: boolean;
begin
  Result := False;
  try
    if (FVault.Seen <> '') and FileExists(FVault.FileName) then
      Result := Sha256Hex(ReadFileBytes(FVault.FileName)) <> FVault.Seen;
  except
    on Exception do ;
  end;
end;

// Changes from before the lock that could not be saved then, or the vault as
// it was open when another program had changed the file.
procedure TfrmMain.OfferDraft;
var
  Data: TBytes;
  Answer: TModalResult;
  Other, ForFile: boolean;
  Theirs: integer;
begin
  // the file that was just read is not the one they were made on
  Other := (FDraftSeen <> '') and (FDraftSeen <> FVault.Seen);
  ForFile := FDraftForFile;
  FDraftForFile := False;
  // the file is the one from before after all
  if ForFile and not Other then
  begin
    FDraft := nil;
    Exit;
  end;
  if Other then
    Answer := Ask('Vault file changed', 'The vault file was changed by another program, such as a file sync service or a second Agneta, ' +
      'before Agneta locked. Load the changed file, or keep what was open here?', mtWarning, [mrYes, 'Keep mine', mrNo, 'Load the file'])
  else
    Answer := Ask('Unsaved changes', 'The last changes could not be saved before Agneta locked. Save them now?', mtConfirmation, [mrYes, 'Save', mrNo, 'Throw away']);
  Data := FDraft;
  FDraft := nil;
  // only a clear no throws them away
  if Answer = mrNo then
  begin
    FBar.Hide('draft');
    Exit;
  end;
  Theirs := FVault.Revision;
  try
    FVault.TakeSealed(Data, FDraftSeen);
    RefreshList;
    FBar.Hide('draft');
    if Other then
    begin
      // the other file goes to the backups, and the number goes past its own
      FVault.AllowOverwrite;
      FVault.Revision := Max(FVault.Revision, Theirs);
      if SaveVault then
        FToast.Show('Yours was kept. The other file is in the backups folder (Settings, Open the backups folder).');
    end
    // or the next lock keeps them again
    else if SaveVault then
      FToast.Show('Saved.');
  except
    on E: Exception do
    begin
      RefreshList;
      FBar.Show('The changes no longer fit this vault. ' + E.Message, mtError, [], 'draft');
    end;
  end;
end;

// The screen was locked, the computer goes to sleep or another user came.
procedure TfrmMain.DesktopLeft(Sender: TObject);
begin
  if not chkLockWithDesktop.Checked then
    Exit;
  Diag('The desktop was locked.');
  if FLocked then
  begin
    // the phone may be about to say yes
    if Screen.ActiveCustomForm is TfrmPasswordInput then
      Screen.ActiveCustomForm.ModalResult := mrCancel;
    // nor does a password that is still being worked on open it
    FUnlockStale := FUnlockJob <> nil;
    Exit;
  end;
  LockSoon;
end;

procedure TfrmMain.SendSoon(Milliseconds: integer);
begin
  FPhones.SendAll(GetTickCount64 + QWord(Milliseconds));
end;

procedure TfrmMain.SendTo(Peer: TPeer; Milliseconds: integer);
begin
  Peer.SendAt := GetTickCount64 + QWord(Milliseconds);
end;

procedure TfrmMain.StopSending;
begin
  FSending.Drop;
  FSending := nil;
  FSendTo := nil;
end;

// With another master password, changes from the phone cannot be merged. They
// are put aside, and the phone gets the vault from here.
function TfrmMain.KeepPhoneFile(const Problem: string): boolean;
var
  Copied: string;
begin
  Result := False;
  try
    Copied := 'from-phone-' + FormatDateTime('yyyymmdd"-"hhnnss', Now);
    ForceDirectories(FVault.BackupDir);
    WriteFileSafely(FVault.BackupDir + Copied, FFromPhone);
    FBar.Show(Problem + ' It was kept as ' + Copied + ' in the backups folder (Settings, Open the backups folder).', mtWarning, [], 'merge');
    FFromPeer.Merged := HexToBytes(Sha256Hex(FFromPhone));
    SendTo(FFromPeer, 0);
    FFromPhone := nil;
    FFromPeer := nil;
    FAsksMaster := False;
    Result := True;
  except
    on E: Exception do
      FBar.Show('The vault from the phone could not be kept. ' + WithoutFolder(E.Message), mtError, [], 'merge');
  end;
end;

// A file from the phone that could not be read may hold changes made there, so
// the phone keeps it: a copy is put aside once, and nothing is sent in its place.
procedure TfrmMain.SetPhoneFileAside(Peer: TPeer; const Problem: string);
var
  Copied, Hash: string;
begin
  Hash := Sha256Hex(FFromPhone);
  Copied := '';
  if Hash <> FSetAside then
  try
    Copied := 'from-phone-' + FormatDateTime('yyyymmdd"-"hhnnss', Now);
    ForceDirectories(FVault.BackupDir);
    WriteFileSafely(FVault.BackupDir + Copied, FFromPhone);
    FSetAside := Hash;
  except
    Copied := '';
  end;
  FFromPhone := nil;
  FFromPeer := nil;
  Peer.Note := Problem + ' Nothing was merged or replaced.';
  if Copied <> '' then
    FBar.Show(Peer.Note + ' A copy was kept as ' + Copied + ' in the backups folder (Settings, Open the backups folder). Update Agneta on this computer and on the phone.',
      mtWarning, [], 'merge');
  WriteLog(Peer.Note);
  SendTo(Peer, SyncMinutes * 60000);
end;

// The phone's file stays where it is and is not fetched again while it is the
// same one. A password typed for it is of no use anymore.
procedure TfrmMain.LeavePhoneFile(Peer: TPeer; const Data: TBytes; const Problem, Advice: string);
begin
  FFromPhone := nil;
  FFromPeer := nil;
  FPhoneMaster := '';
  Peer.Unread := HexToBytes(Sha256Hex(Data));
  if Peer.Note <> Problem then
  begin
    FBar.Show(Problem + Advice, mtWarning, [], 'merge');
    WriteLog(Problem);
  end;
  Peer.Note := Problem;
  Peer.UnreadNote := Problem;
  SendTo(Peer, SyncMinutes * 60000);
end;

function TfrmMain.CheckPhoneMaster(const APassword: string; out AMessage: string): boolean;
var
  Lock: TVaultLock;
begin
  AMessage := '';
  Screen.Cursor := crHourGlass;
  try
    try
      Lock := ReadLock(FFromPhone);
      UnlockWithPassword(Lock, APassword);
    except
      on E: Exception do
        AMessage := E.Message;
    end;
  finally
    Screen.Cursor := crDefault;
  end;
  Result := AMessage = '';
end;

procedure TfrmMain.AskPhoneMaster;
var
  Dlg: TfrmPasswordInput;
begin
  Dlg := TfrmPasswordInput.Create(nil);
  try
    Dlg.Caption := 'Master password';
    Dlg.lblTitle.Caption := BoolToStr(FKeyChanged, 'Master password from before the new key', 'Master password of the vault on the phone');
    Dlg.btnUnlock.Caption := 'Next';
    Dlg.OnCheck := @CheckPhoneMaster;
    Dlg.PositionNear(Rect(0, 0, 0, 0));
    if Dlg.ShowModal = mrOk then
    begin
      FPhoneMaster := Dlg.edtPassword.Text;
      FAsksMaster := False;
    end;
  finally
    Dlg.Free;
  end;
end;

procedure TfrmMain.WipePhoneSecret;
begin
  if FPhoneSecret <> nil then
    FillChar(FPhoneSecret[0], Length(FPhoneSecret), 0);
  FPhoneSecret := nil;
  FSecretOf := nil;
end;

// After a pairing, or when the vault came with the key of another computer.
// True when the vault has to be saved.
function TfrmMain.KeepPhoneKey: boolean;
var
  Lock: TVaultLock;
  Key: TSecurityKey;
begin
  Result := (FPhoneSecret <> nil) and (FPhones.Find(FSecretOf) <> nil);
  if not Result then
    Exit;
  Lock := FVault.Lock;
  for Key in Lock.Keys do
    if SameBytes(Key.Credential, FSecretOf) then
      Exit(False);
  AddSecurityKey(Lock, FSecretOf, FPhoneSecret, kkPhone);
  FVault.Lock := Lock;
end;

// Merges what came from the phone: changes made there, or on another computer.
procedure TfrmMain.TakePhoneChanges;
var
  Data: TBytes;
  Peer: TPeer;
  IsChanged, Same, Done: boolean;
begin
  // an entry that is being looked at stays as it is
  if FAsksMaster or DialogOpen or ((Screens.PageIndex <> pgList.PageIndex) and (Screens.PageIndex <> pgSettings.PageIndex)) or
    ((frmAutoInput <> nil) and frmAutoInput.Visible) then
    Exit;
  Data := FFromPhone;
  Peer := FFromPeer;
  try
    IsChanged := FVault.TakeChanges(Data, FPhones.IDs, Same, FPhoneMaster);
  except
    on EVaultLocked do
    begin
      FAsksMaster := True;
      // after a new key here the phone's file is the one from before, not one of another computer
      if FKeyChanged then
        FBar.ShowQuestion('The vault on the phone is from before this vault got its new key. Type the master password it had then to merge the phone''s changes, ' +
          'or replace the phone''s vault.', mtWarning, [mrYes, 'Type it...', mrNo, 'Replace the phone''s vault'], 'master')
      else
        FBar.ShowQuestion('The vault on the phone has a different master password. It may have been changed on another computer.', mtWarning,
          [mrYes, 'Type it...', mrNo, 'Replace the phone''s vault'], 'master');
      Exit;
    end;
    on EOtherVault do
    begin
      // neither one is replaced; sync waits until one side is set up again
      LeavePhoneFile(Peer, Data, 'The phone has a different vault from this one. Nothing was merged or replaced.',
        ' To use this vault there, forget the phone under Phone in the menu and connect it again.');
      Exit;
    end;
    on ENewerVault do
    begin
      // the phone's file is the better one; it stays, and so does this one
      LeavePhoneFile(Peer, Data, 'The phone has a newer Agneta than this computer. Nothing was merged or replaced.',
        ' Update Agneta on this computer, and the two sync again.');
      Exit;
    end;
    on E: Exception do
    begin
      SetPhoneFileAside(Peer, 'The vault from the phone could not be read. ' + WithoutFolder(E.Message));
      Exit;
    end;
  end;
  FFromPhone := nil;
  FFromPeer := nil;
  FPhoneMaster := '';
  // the vault may have the key of another computer now
  FLog.Open(FVault.Lock.DataKey);
  if KeepPhoneKey then
  begin
    Same := False;
    IsChanged := True;
  end;
  if IsChanged then
    RefreshList;
  if Same then
    Done := SaveVault(Data)
  else
    // also when an earlier save failed: the phone lets go of its changes next
    Done := not (IsChanged or FUnsaved) or SaveVault;
  if not Done then
  begin
    SendTo(Peer, SyncMinutes * 60000);
    Exit;
  end;
  Peer.Merged := HexToBytes(Sha256Hex(Data));
  if IsChanged then
  begin
    WriteLog('Changes from ' + Peer.Phone.Name + ' were merged.');
    FToast.Show('Changes from ' + Peer.Phone.Name + ' were merged.');
    GetIcons;
  end;
  if not PeerReady(Peer) then
    FBar.Show('The vault has a new master password now. Connect ' + Peer.Phone.Name + ' again, with Phone in the menu, to unlock this computer with it.',
      mtInformation, [], 'merge');
  // a save has told the others already
  SendTo(Peer, 0);
end;

// Keeps a line to each phone, and locks when the phone went away. The line
// also spares the desktop a notice for each call.
procedure TfrmMain.WatchPhone;
var
  I: integer;
begin
  for I := 0 to FPhones.Count - 1 do
    WatchLine(FPhones[I]);
end;

procedure TfrmMain.WatchLine(Peer: TPeer);
var
  Reason: string;
begin
  if not (FPhoneSyncs or chkLockWithPhone.Checked) then
  begin
    Peer.HangUp;
    Exit;
  end;
  if Peer. Near = nil then
  begin
    if (GetTickCount64 < Peer.NearAt) or DialogOpen then
      Exit;
    Peer.NearAt := GetTickCount64 + 60000;
    if PeerReady(Peer) then
      Peer. Near := TNearJob.Create(Peer.Phone);
    Exit;
  end;
  if FPhoneSyncs and (FSendTo <> Peer) and Peer. Near.PhoneChanged then
    SendTo(Peer, 0);
  Reason := Peer. Near.Leaving;
  if Peer. Near.Step in [psDone, psFailed] then
  begin
    if Peer. Near.Reason <> '' then
      Reason := Peer. Near.Reason;
    Peer.HangUp;
    Peer.NearAt := GetTickCount64 + 60000;
  end;
  if not chkLockWithPhone.Checked or (Reason = '') or FLocked then
    Exit;
  // The phone that opened the vault is the one that counts. When none did, it
  // stays open as long as another phone is near.
  if FPhones.Find(FSecretOf) <> nil then
  begin
    if not SameBytes(FSecretOf, Peer.Phone.ID) then
      Exit;
  end
  else if FPhones.AnyNear(Peer) then
    Exit;
  WriteLog('Locking: ' + Reason + '.');
  // the figure after the comma is for the log
  FToast.Show('Locked: ' + Copy(Reason, 1, Pos(',', Reason + ',') - 1) + '.');
  LockSoon;
end;

procedure TfrmMain.StopCalls;
var
  I: integer;
begin
  for I := 0 to FPhones.Count - 1 do
  begin
    FPhones[I].HangUp;
    FPhones[I].NearAt := GetTickCount64 + 5000;
  end;
  StopSending;
  FAppJob.Drop;
  FAppJob := nil;
  FAppTo := nil;
end;

// One of the phones has an app that takes a newer one over Bluetooth.
function TfrmMain.CanSendApp: boolean;
begin
  Result := OutdatedPeer <> nil;
end;

// The picked phone when its app is old, else the first one with an old app.
function TfrmMain.OutdatedPeer: TPeer;

  function IsOld(Peer: TPeer): boolean;
  begin
    Result := (Peer <> nil) and (Peer.App <> '') and (Peer.App <> '0') and IsNewer(FAppVersion, Peer.App) and PeerReady(Peer);
  end;

var
  I: integer;
begin
  Result := PickedPeer;
  if IsOld(Result) then
    Exit;
  for I := 0 to FPhones.Count - 1 do
    if IsOld(FPhones[I]) then
      Exit(FPhones[I]);
  Result := nil;
end;

procedure TfrmMain.SendAppSoon(Sender: TObject);
begin
  FAppVersion := VersionOfApp(PhoneAppFile);
  StartApp(OutdatedPeer);
end;

procedure TfrmMain.StartApp(Peer: TPeer);
begin
  if (Peer = nil) or (FAppTo <> nil) or not PeerReady(Peer) then
    Exit;
  FBar.Hide('app');
  Peer.AppNote := '';
  FAppTo := Peer;
  // asked for in the middle of a sync, the timer starts it once that one ends
  if FSending = nil then
    WatchSending;
  ShowPhone;
end;

procedure TfrmMain.WatchApp;
var
  Peer: TPeer;
begin
  if FAppJob = nil then
  begin
    FAppJob := TAppJob.Create(FAppTo.Phone, PhoneAppFile, FAppVersion);
    Exit;
  end;
  if not (FAppJob.Step in [psDone, psFailed]) then
    Exit;
  Peer := FAppTo;
  if FAppJob.Step = psFailed then
  begin
    Peer.AppNote := FAppJob.Problem;
    WriteLog('The app was not sent to the phone: ' + Peer.AppNote);
  end
  else if FAppJob.Sent then
  begin
    Peer.AppNote := Format('Version %s was sent to %s. On the phone, tap Agneta''s notification to install it.', [FAppVersion, Peer.Phone.Name]);
    WriteLog(Format('Version %s of the app was sent to %s.', [FAppVersion, Peer.Phone.Name]));
    // the next call tells whether it was installed
    SendTo(Peer, 60000);
  end
  else
    Peer.App := FAppJob.AppVersion;
  if ((FPhoneWin = nil) or not FPhoneWin.Visible) and (Peer.AppNote <> '') then
    FToast.Show(Peer.AppNote);
  FAppJob.Drop;
  FAppJob := nil;
  FAppTo := nil;
end;

// With the question about them, if there is one.
procedure TfrmMain.DropPhoneChanges;
begin
  FFromPhone := nil;
  FFromPeer := nil;
  FPhoneMaster := '';
  FAsksMaster := False;
  FBar.Hide('master');
end;

// Keeps computer and phone the same, in the background.
procedure TfrmMain.WatchSending;
var
  Data: TBytes;
  Peer: TPeer;
begin
  if (FAppTo <> nil) and (FSending = nil) then
  begin
    WatchApp;
    Exit;
  end;
  if FPhoneSyncs and (FFromPhone <> nil) and not FLocked then
  begin
    TakePhoneChanges;
    Exit;
  end;
  if FSending = nil then
  begin
    if DialogOpen then
      Exit;
    Peer := FPhones.NextDue(GetTickCount64);
    if Peer = nil then
      Exit;
    Peer.SendAt := 0;
    if not FPhoneSyncs or not PeerReady(Peer) then
      Exit;
    try
      Data := ReadFileBytes(FVaultFile);
    except
      on E: Exception do
      begin
        // a drive that was unplugged, for example; it is tried again later
        Peer.Note := 'The vault file could not be read: ' + WithoutFolder(E.Message);
        SendTo(Peer, SyncMinutes * 60000);
        Exit;
      end;
    end;
    // only a file that is known to open
    if Sha256Hex(Data) = FGoodFile then
    begin
      FSendStarted := GetTickCount64;
      FSendText := FVault.RevisionText;
      FSendTo := Peer;
      FSending := TSendJob.Create(Peer.Phone, Data, Peer.Merged, AttachmentFiles, FVault.AttachmentDir, Peer.Unread);
    end
    else
      Peer.Note := 'The vault file changed on disk. Lock and unlock Agneta first.';
    Exit;
  end;
  Peer := FSendTo;
  if not (FSending.Step in [psDone, psFailed]) then
  begin
    // the phone fell silent in the middle of it; many files may take long
    if GetTickCount64 - Max(FSendStarted, FSending.LastMove) > 5 * 60000 then
    begin
      StopSending;
      Peer.Note := Peer.Phone.Name + ' stopped answering.';
      WriteLog(Peer.Note);
      SendTo(Peer, SyncMinutes * 60000);
    end;
    Exit;
  end;
  if FSending.AppVersion <> '' then
  begin
    Peer.App := FSending.AppVersion;
    FAppVersion := VersionOfApp(PhoneAppFile);
    // asked for on the phone, it goes without a question here
    if FSending.AsksApp and IsNewer(FAppVersion, Peer.App) then
    begin
      WriteLog('The phone asked for a newer version of the app.');
      StartApp(Peer);
    end
    else
      OfferApp;
  end;
  if FSending.Step = psFailed then
  begin
    if Peer.SendAt = 0 then
      SendTo(Peer, SyncMinutes * 60000);
    // not again for each try
    if Peer.Note <> FSending.Problem then
      WriteLog(FSending.Problem);
    Peer.Note := FSending.Problem;
  end
  else if FSending.Outcome = deUnread then
  begin
    // as before: the note is the one from then, and nothing is logged again
    Peer.Note := Peer.UnreadNote;
    SendTo(Peer, SyncMinutes * 60000);
  end
  else
  begin
    if Peer.Note <> '' then
      WriteLog(Peer.Phone.Name + ' was reached again.');
    Peer.Note := '';
    if FSending.Outcome = deSent then
      WriteLog(Format('%s went to %s in %.1f seconds.', [FSendText, Peer.Phone.Name, (GetTickCount64 - FSendStarted) / 1000]));
    if FSending.FilesSent + FSending.FilesGot > 0 then
      WriteLog(Format('Attached files: %d went to the phone, %d came from it.', [FSending.FilesSent, FSending.FilesGot]));
    if FSending.FilesProblem <> '' then
      Diag('Phone: the files did not go: ' + FSending.FilesProblem);
    case FSending.Outcome of
      // another call follows, and that one brings the two together
      deChanges:
      begin
        FFromPhone := FSending.Theirs;
        FFromPeer := Peer;
      end;
      deNotWanted: Peer.Note := 'The phone is set to unlock this computer only. Choose "Keep my passwords on this phone" there first.';
      else
      begin
        Peer.LastSync := Now;
        Peer.Has := FSendText;
        // the phone has this file now, and the next one follows it
        Peer.Merged := HexToBytes(Sha256Hex(FSending.Vault));
      end;
    end;
    // also when not wanted: the phone may be set to keep them later
    if (FSending.Outcome in [deSent, deSame, deNotWanted]) and (Peer.SendAt = 0) then
      SendTo(Peer, SyncMinutes * 60000);
  end;
  StopSending;
end;

// Each file once, also those of entries in the trash, which can come back.
function TfrmMain.AttachmentFiles: TAttachmentFiles;
var
  E: TVaultEntry;
  A: TAttachment;
  F: TAttachmentFile;
  Seen: TStringList;
begin
  Result := nil;
  Seen := TStringList.Create;
  try
    Seen.Sorted := True;
    for E in FVault.Entries do
      for A in E.Attachments do
        if Seen.IndexOf(A.ID) < 0 then
        begin
          Seen.Add(A.ID);
          F.ID := A.ID;
          F.Key := HexToBytes(A.Key);
          F.Sha256 := HexToBytes(A.Sha256);
          Insert(F, Result, Length(Result));
        end;
  finally
    Seen.Free;
  end;
end;

// True when this vault can be opened by that phone; Index is its place among
// the keys.
function TfrmMain.PeerReady(Peer: TPeer; out Index: integer): boolean;
var
  Lock: TVaultLock;
  I: integer;
begin
  Index := -1;
  try
    Lock := FVault.LockInFile;
    for I := 0 to High(Lock.Keys) do
      if (Lock.Keys[I].Kind = kkPhone) and SameBytes(Lock.Keys[I].Credential, Peer.Phone.ID) then
      begin
        Index := I;
        Exit(True);
      end;
  except
    // the password way says what is wrong with the file
    on Exception do ;
  end;
  Result := False;
end;

function TfrmMain.PeerReady(Peer: TPeer): boolean;
var
  Index: integer;
begin
  Result := PeerReady(Peer, Index);
end;

// Any of the phones opens this vault.
function TfrmMain.PhoneReady: boolean;
var
  I: integer;
begin
  for I := 0 to FPhones.Count - 1 do
    if PeerReady(FPhones[I]) then
      Exit(True);
  Result := False;
end;

// The one the phone window is about, or nil without a phone.
function TfrmMain.PickedPeer: TPeer;
var
  I: integer;
begin
  I := 0;
  if FPhoneWin <> nil then
    I := FPhoneWin.Picked;
  if (I < 0) or (I >= FPhones.Count) then
    I := 0;
  if FPhones.Count = 0 then
    Result := nil
  else
    Result := FPhones[I];
end;

function TfrmMain.GetPhoneState: string;
begin
  Result := '';
  if FPhones <> nil then
    Result := FPhones.State;
end;

procedure TfrmMain.SetPhoneState(const Value: string);
begin
  if FPhones <> nil then
    FPhones.State := Value;
end;

function TfrmMain.TrySecret(const Phone: TPhone; const Secret: TBytes; out AMessage: string): boolean;
var
  Peer: TPeer;
  Index: integer;
begin
  Result := False;
  AMessage := Phone.Name + ' does not open this vault. Connect it again with Phone in the menu.';
  Peer := FPhones.Find(Phone.ID);
  if (Peer = nil) or not PeerReady(Peer, Index) then
    Exit;
  try
    FVault.LoadWithKey(Index, Secret);
    WipePhoneSecret;
    FPhoneSecret := Copy(Secret);
    FSecretOf := Copy(Phone.ID);
    Peer.LastUnlock := Now;
    Result := True;
    WriteLog('Unlocked with ' + Phone.Name + '.');
    Diag('Unlocked with the phone.');
  except
    on E: Exception do
      AMessage := E.Message;
  end;
end;

procedure TfrmMain.btnPhoneClick(Sender: TObject);
begin
  UnlockNear(Rect(0, 0, 0, 0));
end;

// Those that open this vault, the one used last first.
function TfrmMain.PhonesThatOpen: TPhones;
var
  Phone: TPhone;
begin
  Result := nil;
  if FPhoneUnlocks then
    for Phone in FPhones.ByUse do
      if PeerReady(FPhones.Find(Phone.ID)) then
        Insert(Phone, Result, Length(Result));
end;

// A row for each way this vault opens.
function TfrmMain.WaysToUnlock: TPopupRows;
var
  Rows: TPopupRows;
  Lock: TVaultLock;
  Phone: TPhone;
  Names: string;

  procedure Add(Command: TPopupCommand; const Title, Detail: string);
  var
    Row: TPopupRow;
  begin
    Row := Default(TPopupRow);
    Row.Command := Command;
    Row.Title := Title;
    Row.Detail := Detail;
    Insert(Row, Rows, Length(Rows));
  end;

begin
  Rows := nil;
  Names := '';
  for Phone in PhonesThatOpen do
    Names := Names + BoolToStr(Names = '', '', ', ') + Phone.Name;
  if Names <> '' then
    Add(pcUnlockPhone, 'Unlock with your phone', Names);
  Lock := Default(TVaultLock);
  try
    Lock := FVault.LockInFile;
  except
    // the password way says what is wrong with the file
    on Exception do ;
  end;
  {$IFDEF LINUX}
  // only there can Agneta talk to one
  if SecurityKeyCount(Lock) > 0 then
    Add(pcUnlockKey, 'Unlock with your security key', '');
  {$ENDIF}
  Add(pcUnlock, 'Unlock with the master password', '');
  if RecoveryKeyIndex(Lock) >= 0 then
    Add(pcUnlockWords, 'Forgot it? Use the recovery words...', '');
  Result := Rows;
end;

// The security key or the recovery words, asked for at Place.
procedure TfrmMain.UseOtherWay(Way: TPopupCommand; const Place: TRect);
begin
  FFromList := True;
  try
    if Way = pcUnlockWords then
    begin
      // it goes on with a new master password, which is no matter of a box
      mnuTrayOpenClick(nil);
      btnRecoveryUnlockClick(nil);
      Exit;
    end;
    AskNear := Place;
    btnKeyUnlockClick(nil);
  finally
    FFromList := False;
    AskNear := Default(TRect);
  end;
end;

// The way that was chosen in the list at a box or a window.
procedure TfrmMain.UnlockFrom(Way: TPopupCommand);
var
  Field: TLoginField;
  Window: TWindowHandle;
  ForWindow: boolean;
begin
  // other boxes may tell of themselves while the question is open
  Field := FField;
  Window := FFieldWindow;
  ForWindow := FWindowOffer;
  if Way in [pcUnlockKey, pcUnlockWords] then
    UseOtherWay(Way, Field.Bounds)
  else
    UnlockNear(Field.Bounds, Way = pcUnlockPhone);
  if Way = pcUnlockWords then
    Exit;
  // also after Cancel, to choose another way
  FBackTo := Window;
  FBackField := Field;
  FBackOffer := ForWindow;
  FBackSince := GetTickCount64;
  FBackSeen := 0;
  GoBackToBox;
end;

// Back to the window the vault was unlocked for, till the list is there again.
// To ask for that once is not enough: Agneta's own window may come in front in
// between, and a box that tells of itself just then gets a list that goes away.
procedure TfrmMain.GoBackToBox;
const
  SettleMs = 1500;
  MostMs = 5000;
var
  Wnd: TWindowHandle;
  Waited: QWord;
  Field: TLoginField;
  Form: TLoginForm;
  HasIt: boolean;
begin
  if (FBackTo = 0) or (WindowMgr = nil) then
    Exit;
  Waited := GetTickCount64 - FBackSince;
  if (Waited > MostMs) or WindowClosed(FBackTo) then
  begin
    FBackTo := 0;
    Exit;
  end;
  if DialogOpen then
    Exit;
  Wnd := WindowNow;
  if Wnd <> FBackTo then
  begin
    // after a moment another program in front is where the person went
    if (Wnd = 0) or (Waited < SettleMs) or (WindowMgr.GetWindowPID(Wnd) = GetProcessID) then
      WindowMgr.ActivateWindow(FBackTo)
    else
      FBackTo := 0;
    Exit;
  end;
  if FPopup.Visible then
  begin
    // it may have come up before its window was in front
    FFieldWindow := Wnd;
    Inc(FBackSeen);
    if FBackSeen > 3 then
      FBackTo := 0;
    Exit;
  end;
  if FBackOffer then
    // it counts as a window that just came in front
    FLastWindow := 0;
  if FWatch = nil then
    Exit;
  Field := FWatch.Current;
  if (Field.Kind <> lfNone) and (longword(Field.ProcessID) = WindowMgr.GetWindowPID(Wnd)) then
    OfferAt(Field)
  else if not FBackOffer and (FBackField.Kind <> lfNone) and (Waited > SettleMs) then
  begin
    Form := TLoginForm.Create(FBackField);
    try
      HasIt := Form.HasFocus(FBackField.Box);
    finally
      Form.Free;
    end;
    if HasIt then
      FWatch.TellAgain(FBackField);
  end;
end;

// On the locked page, or in a window when that page is not what one looks at.
procedure TfrmMain.LockSays(const AText: string);
begin
  lblLockInfo.Caption := AText;
  if FFromList then
    Ask('Unlock Agneta', AText, mtWarning, [mrOk, 'OK']);
end;

// When a question closes, the main window gets the focus a moment later. What is
// shown next waits for that, or it would lose the focus at once.
procedure TfrmMain.LetSettle;
const
  SettleMs = 200;
var
  Start: QWord;
begin
  Start := GetTickCount64;
  Inc(FDialogs);
  try
    repeat
      Application.ProcessMessages;
      Sleep(10);
    until GetTickCount64 - Start > SettleMs;
  finally
    Dec(FDialogs);
  end;
end;

// With every way this vault opens. One that did not work out leads back here.
function TfrmMain.UnlockNear(const ARect: TRect; AskPhone: boolean): boolean;
var
  Dlg: TfrmPasswordInput;
  Phones: TPhones;
  Ways: TPopupRows;
  Row: TPopupRow;
  Key, Words: boolean;
  Answer: TModalResult;
begin
  if not FLocked then
    Exit(True);
  Ways := WaysToUnlock;
  Key := False;
  Words := False;
  for Row in Ways do
  begin
    Key := Key or (Row.Command = pcUnlockKey);
    Words := Words or (Row.Command = pcUnlockWords);
  end;
  Phones := PhonesThatOpen;
  repeat
    Dlg := TfrmPasswordInput.Create(nil);
    try
      Dlg.OnCheck := @TryPassword;
      if Phones <> nil then
      begin
        // the held line stays, so the radio is already connected for the call
        StopSending;
        FAppJob.Drop;
        FAppJob := nil;
        FAppTo := nil;
        Dlg.AskPhones(Phones, @TrySecret, AskPhone);
      end;
      Dlg.OfferWays(Key, Words);
      Dlg.PositionNear(ARect);
      Answer := Dlg.ShowModal;
    finally
      Dlg.Free;
    end;
    // the phone was asked once; after this it waits for its button
    AskPhone := False;
    case Answer of
      mrOk: AfterUnlock;
      mrYes: UseOtherWay(pcUnlockKey, ARect);
      mrRetry: UseOtherWay(pcUnlockWords, ARect);
    end;
    LetSettle;
  until not FLocked or not (Answer in [mrYes, mrRetry]);
  Result := not FLocked;
end;

procedure TfrmMain.mnuTrayLockClick(Sender: TObject);
begin
  if FLocked then
    mnuTrayOpenClick(nil)
  else
    LockVault(nil);
end;

// The code behind a dialog still works with the vault when it closes, so
// nothing may lock, reload or open entries until then.
function TfrmMain.DialogOpen: boolean;
begin
  Result := (Application.ModalLevel > 0) or (FDialogs > 0);
end;

function TfrmMain.PickFile(Dialog: TOpenDialog): boolean;
begin
  Inc(FDialogs);
  try
    Result := Dialog.Execute and not FLockDue;
  finally
    Dec(FDialogs);
  end;
end;

// Cancel when the lock fell due while the question was open.
function TfrmMain.Ask(const ATitle, AText: string; Kind: TMsgDlgType; Buttons: array of const): TModalResult;
begin
  Inc(FDialogs);
  try
    Result := AskQuestion(ATitle, AText, Kind, Buttons);
    if FLockDue then
      Result := mrCancel;
  finally
    Dec(FDialogs);
  end;
end;

procedure TfrmMain.LockVault(Sender: TObject);
var
  Fields: TKindFields;
begin
  if FLocked or DialogOpen then
    Exit;
  Diag('Locked.');
  FLockDue := False;
  FKeyAsked := False;
  if FPhoneWin <> nil then
    FPhoneWin.Hide;
  FBar.Hide('app');
  FAppOffered := False;
  // Changes on the screen are kept, as nobody may be there to ask. It locks
  // even when they cannot be saved.
  if FEdited and not StoreEntry(True) then
    FBar.Show('The last changes could not be saved. They are kept until you unlock again; do not quit Agneta before that.', mtWarning, [], 'draft');
  FPictures.Stop;
  if FPictures.Unsaved then
    SaveVault;
  FPictures.Clear;
  DropOpenedFiles;
  // also when another program changed the file and that is not answered yet:
  // the unlock reads the file, and what is open here would be gone
  if (FUnsaved or FileIsOther) and (FDraft = nil) then
  begin
    FDraftForFile := not FUnsaved;
    FDraft := FVault.Sealed;
    FDraftSeen := FVault.Seen;
  end;
  FBar.Hide('reload');
  FUnsaved := False;
  DropEntry;
  FShown := nil;
  FTrash := nil;
  FPicked := nil;
  DropPhoneChanges;
  WipePhoneSecret;
  FPhones.ForgetMerged;
  FAudit := nil;
  FCodes := nil;
  grdCodes.RowCount := 0;
  grdList.RowCount := 0;
  grdAudit.RowCount := 0;
  grdTrash.RowCount := 0;
  grdMade.RowCount := 0;
  mnuMade.Items.Clear;
  FFilling := True;
  try
    edtName.Text := '';
    edtUser.Text := '';
    edtPassword.Text := '';
    edtSecret.Text := '';
    edtURL.Text := '';
    edtNotes.Text := '';
    edtGroup.Text := '';
    edtGroup.Items.Clear;
    lblEntry.Caption := '';
    lblEntryInfo.Caption := '';
    lblCode.Caption := '';
    edtPassGen.Text := '';
    lstFiles.Clear;
    for Fields in FKindFields do
      Fields.Clear;
  finally
    FFilling := False;
  end;
  ClearCopied;
  if FLogWin <> nil then
  begin
    FLogWin.Hide;
    FLogWin.pgLog.LoadHTML('');
  end;
  WriteLog('Locked.');
  // the line to the phone stays: closing it and calling again for each sync
  // made the desktop tell of the phone coming and going every few minutes
  FLog.Close;
  FCode := Default(TCodeSetup);
  FNewPassword := '';
  FPageCode := '';
  if frmAutoInput <> nil then
    frmAutoInput.Clear(nil);
  FLockedMemory.Learn(FVault);
  FVault.WipeKey;
  FVault.Free;
  FVault := TVault.Create(FVaultFile);
  FLocked := True;
  FFollowID := '';
  FPopup.Hide;
  // asked again after the next unlock
  if FSave.Visible then
  begin
    FShelf.Put(FSave.Login, GetTickCount64);
    FSave.Hide;
  end;
  ShowTrayState('LOCKED');
  ShowLock;
end;

// A whole path is longer than a line, and breaks anywhere.
function TfrmMain.WithoutFolder(const AMessage: string): string;
begin
  Result := StringReplace(AMessage, ExtractFilePath(FVaultFile), '', [rfReplaceAll]);
end;

function TfrmMain.SaveVault(const Ready: TBytes): boolean;
var
  Before: TCursor;
begin
  Result := False;
  FUnsaved := True;
  // called inside other slow work too, which keeps its hourglass after this
  Before := Screen.Cursor;
  Screen.Cursor := crHourGlass;
  try
    try
      FVault.Save(Ready);
      FEye.MarkOwnWrite(FVault.FileName);
      Result := True;
      FUnsaved := False;
      FPictures.Unsaved := False;
      FBar.Hide('save');
      FGoodFile := FVault.Seen;
      WriteLog(FVault.RevisionText + ' saved' + BoolToStr(FVault.Changes = '', ', the entries are as before', ', ' + FVault.Changes));
      SendSoon(5000);
    except
      on EVaultChanged do
        AskReload;
      on E: Exception do
      begin
        FBar.Show('The vault could not be saved. The file on disk is as it was. ' + WithoutFolder(E.Message), mtError, [], 'save');
        WriteLog('The vault could not be saved. ' + WithoutFolder(E.Message));
      end;
    end;
  finally
    Screen.Cursor := Before;
  end;
end;

// Making the key from a password takes a second or more, so the hourglass
// shows meanwhile.
procedure TfrmMain.SetVaultPassword(const Password: string);
begin
  Screen.Cursor := crHourGlass;
  try
    FVault.Password := Password;
  finally
    Screen.Cursor := crDefault;
  end;
end;

// New keys for the vault, with the same or another password. No phone opens it
// then. False when that could not be saved, and all is as before.
function TfrmMain.SetMaster(const Password: string): boolean;
var
  Before, Lock: TVaultLock;
  WasUnsaved: boolean;
  Key: TSecurityKey;
begin
  Before := FVault.Lock;
  WasUnsaved := FUnsaved;
  SetVaultPassword(Password);
  // words in an older copy of the vault stay out when it is merged
  for Key in Before.Keys do
    if Key.Kind = kkWords then
    begin
      Lock := FVault.Lock;
      RemoveRecoveryWords(Lock);
      FVault.Lock := Lock;
      Break;
    end;
  Result := SaveVault;
  if Result then
  begin
    FLog.Open(FVault.Lock.DataKey);
    Exit;
  end;
  FVault.Lock := Before;
  FUnsaved := WasUnsaved;
end;

function TfrmMain.AskNewMaster(out APassword: string): boolean;
var
  Dlg: TfrmNewMasterPassword;
begin
  APassword := '';
  // the window times the making of a key first, to show what it costs
  Screen.Cursor := crHourGlass;
  try
    Dlg := TfrmNewMasterPassword.Create(nil);
  finally
    Screen.Cursor := crDefault;
  end;
  try
    Result := Dlg.ShowModal = mrOk;
    if Result then
      APassword := Dlg.GetMasterPassword;
  finally
    Dlg.Free;
  end;
end;

// The vault comes locked. When the phone let this computer in, the secret
// it was given opens it; else the master password, and only then can the
// phone's key for this computer go in.
procedure TfrmMain.btnFirstPhoneClick(Sender: TObject);
var
  Dlg: TfrmPhone;
  Msg: string;
begin
  Dlg := TfrmPhone.Create(nil);
  try
    Dlg.Fetches := True;
    if (Dlg.ShowModal <> mrOk) or FileExists(FVaultFile) then
      Exit;
    try
      FPhones.Keep(Dlg.Phone);
      WriteFileSafely(FVaultFile, Dlg.Vault);
      FEye.MarkOwnWrite(FVaultFile);
      FPhoneSecret := Copy(Dlg.Secret);
      FSecretOf := Copy(Dlg.Phone.ID);
      Diag('Set up from the phone.');
      ShowLock;
      lblLockInfo.Caption := 'Your passwords are here. Type the master password once, and this computer is set up.';
      // the phone let this computer in: no master password needed
      if TrySecret(Dlg.Phone, Dlg.Secret, Msg) then
      begin
        WriteLog('This computer was set up with the phone, which let it in.');
        AfterUnlock;
      end;
    except
      on E: Exception do
        lblLockInfo.Caption := 'The vault could not be saved. ' + WithoutFolder(E.Message);
    end;
  finally
    Dlg.Free;
  end;
end;

// A new computer after the old one died: the copy saved from the phone, or a
// backup, becomes the vault here. It is opened as always, with the master
// password or the recovery words.
procedure TfrmMain.btnFirstCopyClick(Sender: TObject);
var
  Data: TBytes;
begin
  if not PickFile(dlgVaultCopy) or FileExists(FVaultFile) then
    Exit;
  try
    Data := ReadFileBytes(dlgVaultCopy.FileName, 512 * 1024 * 1024);
    if (Length(Data) < 64) or (TEncoding.ASCII.GetString(Data, 0, 6) <> 'AGNETA') then
    begin
      Ask('Saved copy', 'That file is not an Agneta vault. On the phone, "Save a copy of the vault..." in the menu makes one.',
        mtWarning, [mrOk]);
      Exit;
    end;
    WriteFileSafely(FVaultFile, Data);
    FEye.MarkOwnWrite(FVaultFile);
    Diag('Set up from a saved copy of the vault.');
    ShowLock;
    lblLockInfo.Caption := 'Your passwords are here. Type the master password to open them. ' + 'Attached files are not in a copy from the phone.';
  except
    on E: Exception do
      Ask('Saved copy', 'The vault could not be put in place. ' + WithoutFolder(E.Message), mtError, [mrOk]);
  end;
end;

procedure TfrmMain.btnFirstNewClick(Sender: TObject);
var
  Password: string;
begin
  if not AskNewMaster(Password) then
    Exit;
  SetVaultPassword(Password);
  if SaveVault then
    AfterUnlock;
end;

function TfrmMain.AskCurrentMaster(out Password: string): boolean;
var
  Dlg: TfrmPasswordInput;
begin
  Dlg := TfrmPasswordInput.Create(nil);
  try
    Dlg.Caption := 'Master password';
    Dlg.lblTitle.Caption := 'Current master password';
    Dlg.btnUnlock.Caption := 'Next';
    Dlg.OnCheck := @CheckCurrentPassword;
    Dlg.PositionNear(Rect(0, 0, 0, 0));
    Result := Dlg.ShowModal = mrOk;
    Password := Dlg.edtPassword.Text;
  finally
    Dlg.Free;
  end;
end;

procedure TfrmMain.btnChangeMasterClick(Sender: TObject);
var
  Password: string;
  HadPhone, HadWords, HadKeys: boolean;
begin
  if not AskCurrentMaster(Password) or not AskNewMaster(Password) then
    Exit;
  HadPhone := PhoneReady;
  HadWords := RecoveryKeyIndex(FVault.Lock) >= 0;
  HadKeys := SecurityKeyCount(FVault.Lock) > 0;
  if not SetMaster(Password) then
    Exit;
  WriteLog('The master password was changed.');
  if HadKeys then
    Ask('Master password changed', 'The vault has a new key, so the security keys no longer open it. ' + 'Add them again in the settings, under Security keys.',
      mtInformation, [mrOk, 'OK']);
  if HadPhone then
    ResetPhones;
  if HadWords then
  begin
    if Ask('Master password changed', 'The vault has a new key, and the recovery words no longer open it. Make new ones now?' +
      BoolToStr(HadPhone, LineEnding + LineEnding + 'Connect the phone again too, and it tells your other computers.', ''), mtInformation,
      [mrYes, 'Make new words', mrNo, 'Later']) = mrYes then
      MakeWords(False);
  end
  else if HadPhone then
    FToast.Show('Master password changed. Connect the phone again, and it tells your other computers.')
  else
    FToast.Show('Master password changed.');
end;

// A new data key under the same password: no copy of the vault from before
// leads to the key of the next one. No phone opens it then.
function TfrmMain.NewVaultKey(const Password: string): boolean;
var
  HadPhone: boolean;
begin
  HadPhone := PhoneReady;
  Result := SetMaster(Password);
  if not Result then
    Exit;
  WriteLog('The vault has a new key.');
  if HadPhone then
    ResetPhones;
end;

// The vault keeps the ways in it had when this one cannot be saved.
function TfrmMain.SaveLock(const Lock: TVaultLock): boolean;
var
  Before: TVaultLock;
begin
  Before := FVault.Lock;
  FVault.Lock := Lock;
  Result := SaveVault;
  if not Result then
    FVault.Lock := Before;
end;

procedure TfrmMain.MakeWords(OldOnesSeen: boolean);
var
  Entropy: TBytes;
  Words: TStringArray;
  Lock: TVaultLock;
  I: integer;
begin
  Entropy := NewRecoveryEntropy;
  try
    Words := EntropyToWords(Entropy);
    if not ShowNewWords(Words) then
    begin
      FToast.Show('No new recovery words were made.');
      Exit;
    end;
    Lock := FVault.Lock;
    SetRecoveryWords(Lock, Entropy);
    if not SaveLock(Lock) then
      Exit;
    WriteLog('New recovery words were made.');
    Ask('Recovery words', 'The words on your paper open the vault now.' + LineEnding + LineEnding +
      'Keep the paper somewhere safe, and never in the same place as a USB stick with the vault on it: whoever finds both gets in. ' +
      'Do not write on it what the words are for.' + BoolToStr(OldOnesSeen, '', LineEnding + LineEnding +
      'Copies of the vault made before today, like backups, still open with any older words. Destroy old papers.'),
      mtInformation, [mrOk]);
  finally
    FillChar(Entropy[0], Length(Entropy), 0);
    for I := 0 to High(Words) do
      Words[I] := '';
  end;
end;

procedure TfrmMain.btnRecoveryWordsClick(Sender: TObject);
var
  Password: string;
  Answer: TModalResult;
  HadWords, Removing, Seen: boolean;
  Lock: TVaultLock;
begin
  if FLocked then
    Exit;
  HadWords := RecoveryKeyIndex(FVault.Lock) >= 0;
  Removing := False;
  if not HadWords then
  begin
    if Ask('Recovery words', 'Recovery words are 24 plain words that open the vault when the master password is forgotten. ' +
      'Agneta shows them once and does not keep them: you write them on paper.' + LineEnding + LineEnding +
      'Whoever has the words and a copy of the vault gets in. So keep the paper safe, never in the same place as a USB stick ' +
      'with the vault on it, and do not write on it what the words are for. No photo of it, and do not type them anywhere else.' + LineEnding +
      LineEnding + 'Without recovery words, a forgotten master password means the vault cannot be opened by anyone, ever. Both ways have a risk; ' +
      'which one is yours to choose.', mtInformation, [mrYes, 'Make recovery words', mrCancel, 'Not now']) <> mrYes then
      Exit;
  end
  else
  begin
    Answer := Ask('Recovery words', Format('This vault has recovery words, made on %s.', [DateToStr(RecoveryWordsMade(FVault.Lock))]) +
      LineEnding + LineEnding + 'Make new ones when you are no longer sure the paper is safe. Without them, only the master password and the phone open the vault.',
      mtInformation, [mrYes, 'Make new ones', mrNo, 'Remove them', mrCancel, 'Close']);
    if (Answer <> mrYes) and (Answer <> mrNo) then
      Exit;
    Removing := Answer = mrNo;
  end;
  if not AskCurrentMaster(Password) then
    Exit;
  Seen := HadWords and (Ask('Recovery words', 'Could someone have seen the old words?' + LineEnding + LineEnding +
    'If so, the vault gets a new key as well. Otherwise the old words, with any older copy of the vault such as a backup, ' +
    'would still lead to the key of this one. The phone has to be connected again after that.', mtConfirmation, [mrNo, 'No, nobody saw them',
    mrYes, 'Maybe, make a new key']) = mrYes);
  if Seen and not NewVaultKey(Password) then
    Exit;
  if not Removing then
  begin
    MakeWords(Seen);
    Exit;
  end;
  Lock := FVault.Lock;
  RemoveRecoveryWords(Lock);
  if not SaveLock(Lock) then
    Exit;
  WriteLog('The recovery words were removed.');
  FToast.Show('The recovery words no longer open the vault.' + BoolToStr(Seen, ' Connect the phone again.', ''));
end;

function TfrmMain.CheckWords(const Typed: string; out AMessage: string): boolean;
var
  Entropy: TBytes;
  Index: integer;
begin
  Result := False;
  if not ReadRecoveryWords(Typed, Entropy, AMessage) then
    Exit;
  try
    Index := RecoveryKeyIndex(FRecovered.LockInFile);
    if Index < 0 then
    begin
      AMessage := 'This vault no longer has recovery words.';
      Exit;
    end;
    FRecovered.LoadWithKey(Index, RecoverySecret(Entropy));
    Result := True;
  except
    on EVaultLocked do
    begin
      AMessage := 'These words do not open this vault. They may be older ones that were replaced.';
      WriteLog('Recovery words that do not open the vault were typed.');
    end;
    on E: Exception do
      AMessage := WithoutFolder(E.Message);
  end;
  FillChar(Entropy[0], Length(Entropy), 0);
end;

// Opens with the words, and then the vault needs a new master password.
procedure TfrmMain.btnRecoveryUnlockClick(Sender: TObject);
var
  Password: string;
  HadPhone, Taken: boolean;
begin
  if not FLocked or (FRecovered <> nil) then
    Exit;
  Taken := False;
  FRecovered := TVault.Create(FVault.FileName);
  try
    if not AskForWords(@CheckWords) then
      Exit;
    WriteLog('Opened with the recovery words.');
    if not AskNewMaster(Password) then
    begin
      lblLockInfo.Caption := 'The vault stays locked until you set a new master password. Use the recovery words again to do that.';
      Exit;
    end;
    FVault.TakeFrom(FRecovered);
    Taken := True;
    AfterUnlock;
    HadPhone := PhoneReady;
    if not SetMaster(Password) then
      Exit;
    WriteLog('The master password was changed after the recovery words.');
    if HadPhone then
      ResetPhones;
    Ask('New master password', 'The vault has a new master password and a new key. The recovery words no longer open it: ' +
      'make new ones in the settings, under Recovery words, and destroy the old paper.' + BoolToStr(HadPhone, LineEnding + LineEnding +
      'Connect the phone again too.', ''), mtInformation, [mrOk]);
  finally
    if not Taken then
      FRecovered.WipeKey;
    FreeAndNil(FRecovered);
  end;
end;

function TfrmMain.VaultHasPhone: boolean;
var
  Key: TSecurityKey;
begin
  Result := False;
  for Key in FVault.Lock.Keys do
    Result := Result or (Key.Kind = kkPhone);
end;

procedure TfrmMain.mnuPhoneClick(Sender: TObject);
begin
  if FLocked then
    Exit;
  if FPhoneWin = nil then
  begin
    FPhoneWin := TfrmPhoneWin.Create(Self);
    FPhoneWin.PopupMode := pmExplicit;
    FPhoneWin.PopupParent := Self;
    FPhoneWin.btnApp.OnClick := @ShowPhoneApp;
    FPhoneWin.btnUpdate.OnClick := @SendAppSoon;
    FPhoneWin.btnConnect.OnClick := @ConnectPhone;
    FPhoneWin.btnForget.OnClick := @ShutOutPhone;
    FPhoneWin.btnRename.OnClick := @RenamePhone;
    FPhoneWin.btnSync.OnClick := @SyncNow;
    FPhoneWin.chkUnlocks.Checked := FPhoneUnlocks;
    FPhoneWin.chkSyncs.Checked := FPhoneSyncs;
    FPhoneWin.chkUnlocks.OnChange := @PhoneWinChecked;
    FPhoneWin.chkSyncs.OnChange := @PhoneWinChecked;
  end;
  FAppVersion := VersionOfApp(PhoneAppFile);
  ShowPhone;
  FPhoneWin.Show;
end;

// Where the app, the connection and the passwords stand.
procedure TfrmMain.ShowPhone;
var
  Peer: TPeer;
  Ready, IsOld: boolean;
  App, Sync, Line: string;
  Lines: array of string;
  I: integer;
begin
  if FPhoneWin = nil then
    Exit;
  Lines := nil;
  for I := 0 to FPhones.Count - 1 do
  begin
    Peer := FPhones[I];
    Line := Peer.Phone.Name;
    if not PeerReady(Peer) then
      Line := Line + ': connect it again'
    else
    begin
      if Peer.IsNear then
        Line := Line + ' · near';
      if Peer.LastSync > 0 then
        Line := Line + ' · synced ' + TimeAgo(Peer.LastSync, Now);
    end;
    Insert(Line, Lines, I);
  end;
  FPhoneWin.ShowPhones(Lines);
  Peer := PickedPeer;
  App := '';
  if Peer <> nil then
    App := Peer.App;
  Ready := (Peer <> nil) and PeerReady(Peer);
  IsOld := Ready and (App <> '') and (App <> '0') and IsNewer(FAppVersion, App);
  if FAppVersion <> '' then
  begin
    if App = '' then
      FPhoneWin.lblApp.Caption := Format('Version %s is here, ready for the phone.', [FAppVersion])
    else if not IsNewer(FAppVersion, App) then
      FPhoneWin.lblApp.Caption := Format('The phone is up to date, with version %s.', [App])
    else if App = '0' then
      FPhoneWin.lblApp.Caption := Format('The phone has an older version. Version %s is here.', [FAppVersion])
    else
      FPhoneWin.lblApp.Caption := Format('The phone has version %s. Version %s is here.', [App, FAppVersion]);
  end
  else
    FPhoneWin.lblApp.Caption := 'The file agneta.apk is missing in the folder of this program.';
  if (FAppJob <> nil) and (FAppTo = Peer) then
  begin
    if FAppJob.Percent = 0 then
      FPhoneWin.lblApp.Caption := 'Connecting to the phone...'
    else
      FPhoneWin.lblApp.Caption := Format('Sending version %s to the phone: %d%%. You can close this window; the status bar shows the progress.',
        [FAppVersion, FAppJob.Percent]);
  end
  else if (FAppTo <> nil) and (FAppTo = Peer) then
    FPhoneWin.lblApp.Caption := 'Connecting to the phone...'
  else if IsOld and (Peer.AppNote <> '') then
    FPhoneWin.lblApp.Caption := Peer.AppNote;
  FPhoneWin.btnUpdate.Enabled := FAppTo = nil;
  FPhoneWin.btnApp.Enabled := FAppVersion <> '';

  if Ready then
    FPhoneWin.lblPhone.Caption := Format('%s is connected.', [Peer.Phone.Name])
  else if Peer <> nil then
    FPhoneWin.lblPhone.Caption := Peer.Phone.Name + ' no longer opens this vault. Connect it again.'
  else if VaultHasPhone then
    FPhoneWin.lblPhone.Caption := 'A phone can open this vault, but it was not connected from this computer. Connect it here too.'
  else if BluetoothWorks then
    FPhoneWin.lblPhone.Caption := 'No phone yet.'
  else
    FPhoneWin.lblPhone.Caption := {$IF DEFINED(LINUX) OR DEFINED(MSWINDOWS)}
      'No phone yet. It takes Bluetooth, which is off or missing on this computer. Turn it on in the system settings.'{$ELSE}'No phone yet. Connecting a phone works only on Linux and Windows so far.'{$ENDIF};
  FPhoneWin.btnConnect.Enabled := BluetoothWorks;

  if not FPhoneSyncs then
    Sync := 'Off. The phone and the computer each keep their own changes.'
  else if (FSending <> nil) and (FSendTo = Peer) then
    Sync := 'Connecting to the phone...'
  else if (FFromPhone <> nil) and (FFromPeer = Peer) then
    Sync := BoolToStr(FAsksMaster, 'The vault on the phone has a different master password.', 'Changes from the phone come in when you go back to the list.')
  else if Peer <> nil then
  begin
    if Peer.LastSync > 0 then
      Sync := Format('Last synced %s.', [TimeAgo(Peer.LastSync, Now)])
    else
      Sync := 'Not synced yet.';
    if Peer.Note <> '' then
      Sync := Sync + ' ' + Peer.Note;
  end;
  if (Peer <> nil) and Peer.IsNear then
    Sync := Sync + ' The phone is near.';
  if not Ready then
    Sync := 'Passwords go to the phone once it is connected.';
  FPhoneWin.lblSync.Caption := Sync;
  FPhoneWin.btnSync.Enabled := FPhoneSyncs and (FSending = nil) and (FFromPhone = nil) and (FAppTo = nil);
  FPhoneWin.ShowParts(FPhones.Count > 0, Ready, (Peer <> nil) or VaultHasPhone, Peer <> nil, IsOld);
end;

// Says once that there is a newer app for the phone.
procedure TfrmMain.OfferApp;
begin
  if FLocked then
    Exit;
  FAppVersion := VersionOfApp(PhoneAppFile);
  if not CanSendApp then
    FBar.Hide('app')
  else if not FAppOffered then
  begin
    FAppOffered := True;
    FBar.ShowQuestion(Format('Version %s of the phone app is here. %s has an older one.', [FAppVersion, OutdatedPeer.Phone.Name]), mtInformation, [mrYes, 'Update...'], 'app');
  end;
end;

procedure TfrmMain.PhoneWinChecked(Sender: TObject);
begin
  FPhoneUnlocks := FPhoneWin.chkUnlocks.Checked;
  if FPhoneSyncs <> FPhoneWin.chkSyncs.Checked then
  begin
    FPhoneSyncs := FPhoneWin.chkSyncs.Checked;
    if FPhoneSyncs then
      SendSoon(0)
    else
    begin
      StopSending;
      DropPhoneChanges;
    end;
  end;
  ShowPhone;
end;

// The vault has a new key, which no phone opens. The next connection takes the
// place of the present one on each phone.
procedure TfrmMain.ResetPhones;
var
  I: integer;
begin
  StopCalls;
  DropPhoneChanges;
  WipePhoneSecret;
  FKeyChanged := True;
  for I := 0 to FPhones.Count - 1 do
    FPhones[I].StartOver;
  ShowPhone;
end;

procedure TfrmMain.ShowPhoneApp(Sender: TObject);
var
  Dlg: TfrmPhoneApp;
begin
  Dlg := TfrmPhoneApp.Create(nil);
  try
    Dlg.ShowModal;
  finally
    Dlg.Free;
  end;
end;

// The password is asked for first: it stays the way in when the phone is
// gone. The vault keeps its key, as other computers may have it too. Only a new
// master password shuts out a phone that was lost.
procedure TfrmMain.ConnectPhone(Sender: TObject);
var
  Dlg: TfrmPhone;
  Password: string;
  Peer: TPeer;
  Lock: TVaultLock;
begin
  Dlg := TfrmPhone.Create(nil);
  try
    Dlg.Known := FPhones.Phones;
    if not AskCurrentMaster(Password) then
      Exit;
    StopCalls;
    if Dlg.ShowModal <> mrOk then
    begin
      // those from before are still there
      SendSoon(3000);
      Exit;
    end;
    Lock := FVault.Lock;
    AddSecurityKey(Lock, Dlg.Phone.ID, Dlg.Secret, kkPhone);
    if not SaveLock(Lock) then
      Exit;
    try
      DropPhoneChanges;
      Peer := FPhones.Keep(Dlg.Phone);
      // the vault may have been opened with another phone, which stays the one
      // that locks it; without one, this is it
      if (FPhoneSecret = nil) or SameBytes(FSecretOf, Peer.Phone.ID) then
      begin
        WipePhoneSecret;
        FPhoneSecret := Copy(Dlg.Secret);
        FSecretOf := Copy(Peer.Phone.ID);
      end;
      ShowPhone;
      SendSoon(1000);
      WriteLog(Format('Paired with the phone %s.', [Dlg.Phone.Name]));
      FToast.Show(Format('%s unlocks Agneta now. The master password' + BoolToStr(FPhones.Count > 1, ' and your other phones still do', ' still does') +
        ' too.', [Dlg.Phone.Name]));
    except
      on E: Exception do
        FBar.Show('The phone could not be remembered. ' + WithoutFolder(E.Message), mtError, [], 'phone');
    end;
  finally
    Dlg.Free;
  end;
end;

procedure TfrmMain.SyncNow(Sender: TObject);
begin
  SendSoon(0);
  WatchSending;
  ShowPhone;
end;

procedure TfrmMain.ShutOutPhone(Sender: TObject);
var
  Password, PhoneName: string;
  Peer: TPeer;
  Lock: TVaultLock;
  Answer: TModalResult;
  I, Others: integer;
begin
  Peer := PickedPeer;
  PhoneName := 'the phone';
  Answer := mrYes;
  if Peer <> nil then
  begin
    PhoneName := Peer.Phone.Name;
    Answer := Ask('Forget ' + PhoneName, 'Do you still have ' + PhoneName + ' yourself? Then it is only disconnected, and nothing else changes.' +
      LineEnding + LineEnding + 'If it is lost or somebody else has it, the vault gets a new key. Other phones, security keys and recovery words have to be set up again after that.'
      + LineEnding + LineEnding + 'Passwords it already has stay on it until they are removed there.', mtConfirmation,
      [mrNo, 'I still have it', mrYes, 'It is lost or stolen', mrCancel, 'Cancel']);
  end;
  if (Answer <> mrYes) and (Answer <> mrNo) then
    Exit;
  if Answer = mrNo then
  begin
    Lock := FVault.Lock;
    RemoveSecurityKey(Lock, Peer.Phone.ID);
    if not SaveLock(Lock) then
      Exit;
  end
  // the same password with a new data key
  else if not AskCurrentMaster(Password) or not SetMaster(Password) then
    Exit;
  StopCalls;
  DropPhoneChanges;
  if Peer <> nil then
  begin
    if SameBytes(FSecretOf, Peer.Phone.ID) then
      WipePhoneSecret;
    FPhones.Drop(Peer);
  end;
  WriteLog(PhoneName + ' was forgotten.');
  Others := 0;
  if Answer = mrYes then
  begin
    // the phone that opened the vault this time can stay
    if KeepPhoneKey then
      SaveVault;
    FKeyChanged := True;
    for I := 0 to FPhones.Count - 1 do
      if not PeerReady(FPhones[I]) then
      begin
        FPhones[I].StartOver;
        Inc(Others);
      end;
  end;
  SendSoon(3000);
  ShowPhone;
  FToast.Show(UpperCase(PhoneName[1]) + Copy(PhoneName, 2, MaxInt) + ' no longer opens the vault.' + BoolToStr(Others > 0, ' Connect your other phones again.', ''));
end;

// The name is kept on this computer only; the phone and the vault do not have it.
procedure TfrmMain.RenamePhone(Sender: TObject);
var
  Peer: TPeer;
  NewName: string;
  Asked: boolean;
begin
  Peer := PickedPeer;
  if Peer = nil then
    Exit;
  NewName := Peer.Phone.Name;
  Inc(FDialogs);
  try
    Asked := InputQuery('Rename the phone', 'The name of this phone on this computer:', NewName);
  finally
    Dec(FDialogs);
  end;
  // Agneta may have locked meanwhile
  if not Asked or FLocked or FLockDue or (Trim(NewName) = '') or (FPhones.Find(Peer.Phone.ID) <> Peer) then
    Exit;
  try
    FPhones.Rename(Peer, Trim(NewName));
  except
    on E: Exception do
      FBar.Show('The name could not be saved. ' + WithoutFolder(E.Message), mtError, [], 'phone');
  end;
  ShowPhone;
  ShowStatus;
end;

procedure TfrmMain.VaultFileChanged(Sender: TObject; const FileName: string; Change: TFileEyeChange);
begin
  // locked, the next unlock reads the file anyway
  if not FLocked and (Change <> fcDeleted) then
    AskReload;
end;

procedure TfrmMain.AskReload;
begin
  FBar.ShowQuestion('The vault file was changed by another program, such as a file sync service or a second Agneta. ' +
    'Load the changed file, or keep what is open here?', mtWarning,
    [mrYes, 'Load the file', mrNo, 'Keep mine'], 'reload');
end;

// The page above ends where the messages begin. They cover the status line.
procedure TfrmMain.BarChanged(Sender: TObject);
begin
  Screens.BorderSpacing.Bottom := Max(0, FBar.StripsHeight - barStatus.Height);
end;

procedure TfrmMain.BarAnswer(Sender: TObject; const Key: string; Answer: TModalResult);
var
  Msg: string;
begin
  if (Key = 'browser') and (Answer = mrYes) and not DialogOpen then
    btnBrowsersClick(nil);
  if (Key = 'app') and (Answer = mrYes) and not FLocked and not DialogOpen then
    if CanSendApp then
    begin
      mnuPhoneClick(nil);
      SendAppSoon(nil);
    end
    else
      ShowPhoneApp(nil);
  if (Key = 'master') and FAsksMaster and not DialogOpen then
  begin
    if Answer = mrYes then
      AskPhoneMaster
    else if Answer = mrNo then
      KeepPhoneFile('The vault on the phone is replaced with the one from here.');
    // closed without an answer, it comes again
    if FAsksMaster then
    begin
      FAsksMaster := False;
      FFromPhone := nil;
      SendTo(FFromPeer, SyncMinutes * 60000);
      FFromPeer := nil;
    end;
  end;
  if Key = 'add' then
    if (Answer = mrYes) and not FLocked and not DialogOpen and (FToAdd <> nil) then
    begin
      mnuNewLoginClick(mnuNewNote);
      edtName.Text := ChangeFileExt(ExtractFileName(FToAdd[0]), '');
      AddWaiting(0);
    end
    else if Answer = mrCancel then
      FToAdd := nil;
  if (Key = 'update') and (Answer = mrYes) and not DialogOpen then
    mnuUpdateClick(nil);
  if (Key = 'browser') and (Answer = mrRetry) and not DialogOpen then
    AskRestart;
  if (Key <> 'reload') or FLocked or DialogOpen then
    Exit;
  if Answer = mrNo then
  begin
    // the other file goes to the backups
    FVault.AllowOverwrite;
    if SaveVault then
      FToast.Show('Yours was kept. The other file is in the backups folder (Settings, Open the backups folder).');
  end;
  if Answer <> mrYes then
    Exit;
  if not LeaveEntry then
    Exit;
  DropEntry;
  FPhones.ForgetMerged;
  Msg := '';
  try
    FVault.Reload;
  except
    on E: Exception do
      Msg := E.Message;
  end;
  if Msg = '' then
  begin
    WriteLog('The vault file had changed on disk and was loaded: ' + FVault.RevisionText);
    AfterUnlock;
  end
  else
  begin
    RefreshList;
    ShowPage(pgList);
    FBar.Show('The vault on disk was not loaded; yours is kept. ' + Msg, mtError, [], 'load');
  end;
end;

{ Import }

procedure TfrmMain.mnuImportClick(Sender: TObject);
begin
  if Ask('Import from LastPass', 'First export your passwords in LastPass: in its vault, under Advanced options, choose Export. ' +
    'It saves a file with every password readable, not locked.' + LineEnding + LineEnding +
    'Choose that file next. Once Agneta has checked it, delete the file, and empty the trash.', mtInformation, [mrOk, 'Choose the file...', mrCancel, 'Cancel']) <> mrOk then
    Exit;
  if PickFile(dlgCsv) then
    ImportFile(dlgCsv.FileName);
end;

procedure TfrmMain.ImportFile(const FileName: string);
var
  Import: TLastPassImport;
  Check: TVault;
  Entry: TVaultEntry;
  Differences: TStringList;
  Password, Report: string;
  Answer, Added: integer;
  Before: integer;
  Saved: TBytes;
  SavedSeen: string;
begin
  if not FLocked then
  begin
    if not LeaveEntry then
      Exit;
    CloseEntry;
    Saved := FVault.Sealed;
    SavedSeen := FVault.Seen;
  end;
  Import := TLastPassImport.Create;
  Differences := TStringList.Create;
  Check := nil;
  try
    try
      Import.ReadFile(FileName);
    except
      on E: Exception do
      begin
        Ask('Import', E.Message, mtError, [mrOk]);
        Exit;
      end;
    end;
    if Import.HasEntities then
    begin
      Answer := Ask('Coded characters', 'Some fields have text like &amp; where a plain & may be meant. ' +
        'LastPass does this when the export is copied from a web page.' + LineEnding + LineEnding + 'Turn it back into plain characters?',
        mtConfirmation, [mrYes, 'Turn back', mrNo, 'Keep as it is', mrCancel]);
      if not (Answer in [mrYes, mrNo]) then
        Exit;
      Import.DecodeEntities := Answer = mrYes;
    end;

    if FLocked then
    begin
      if FileExists(FVault.FileName) then
      begin
        FBar.Show('Unlock the vault first.', mtInformation, [], 'import');
        Exit;
      end;
      if not AskNewMaster(Password) then
        Exit;
      SetVaultPassword(Password);
    end
    else if FVault.LiveCount > 0 then
    begin
      Answer := Ask('Import', Format('The vault already has %d entries.', [FVault.LiveCount]) + LineEnding + LineEnding +
        'Add: what is already there in full is not added twice.' + LineEnding + Format('Replace: the entries that are here now go to the trash, where they stay for %d days.',
        [TrashDays]), mtConfirmation, [mrYes, 'Add', mrNo, 'Replace', mrCancel]);
      if not (Answer in [mrYes, mrNo]) then
        Exit;
      if Answer = mrNo then
        for Entry in FVault.Entries do
          if Entry.Deleted = '' then
            FVault.MoveToTrash(Entry);
    end;

    // adding, saving and reading back a few thousand entries is not instant
    Screen.Cursor := crHourGlass;
    Before := FVault.LiveCount;
    Added := Import.AddTo(FVault, Before > 0);
    WriteLog(Format('Import of %s.', [ExtractFileName(FileName)]));
    if not SaveVault then
    begin
      // back to what was there, as if nothing had been read
      if FLocked then
      begin
        FVault.Free;
        FVault := TVault.Create(FVaultFile);
        Exit;
      end;
      FVault.TakeSealed(Saved, SavedSeen);
      RefreshList;
      Exit;
    end;
    // the proof: what is on disk now, against the export
    Check := TVault.Create(FVault.FileName);
    Check.Lock := FVault.Lock;
    Check.Reload;
    Import.Compare(Check, Differences);
    AfterUnlock;
    Screen.Cursor := crDefault;

    if Differences.Count > 0 then
      Ask('Import', Format('%d entries do not match the export. Keep the CSV file.', [Differences.Count]) + LineEnding + LineEnding + Differences.Text, mtError, [mrOk])
    else
    begin
      Report := Format('Logins in the export: %d. Notes: %d. Added: %d.', [Import.Count - Import.NoteCount, Import.NoteCount, Added]) +
        BoolToStr(Import.Turned > 0, Format(' %d of the notes were bank cards or addresses. They are now bank card and person entries.', [Import.Turned]), '') +
        LineEnding + LineEnding + 'The saved vault was read back and every field matches the export.' + LineEnding + LineEnding +
        'The CSV file holds every password unencrypted. Delete it now, and empty the trash. ' + 'Attached files are not in it; save them from LastPass and attach them here.';
      if Import.Warnings.Count > 0 then
        Report := Report + LineEnding + LineEnding + 'Worth a look, because the rows are unusual:' + LineEnding + Import.Warnings.Text;
      Ask('Import', Report, mtInformation, [mrOk]);
    end;
  finally
    Screen.Cursor := crDefault;
    Check.Free;
    Differences.Free;
    Import.Free;
  end;
end;

{ The icons of the sites }

procedure TfrmMain.GetIcons;
begin
  if not FLocked and (FVault <> nil) and chkIcons.Checked then
    FPictures.Ask(FVault);
end;

procedure TfrmMain.IconFound(Sender: TObject);
begin
  grdList.Invalidate;
end;

procedure TfrmMain.IconsDone(Sender: TObject);
begin
  // one save for all, as each pushes an old backup out
  if FPictures.Unsaved and not DialogOpen then
    SaveVault;
  // for entries that were added meanwhile
  GetIcons;
end;

// Nil when there is none.
function TfrmMain.PictureOf(Entry: TVaultEntry): TGraphic;
begin
  Result := nil;
  if chkIcons.Checked then
    Result := FPictures.PictureOf(FVault, Entry);
end;

procedure TfrmMain.chkIconsChange(Sender: TObject);
begin
  if not chkIcons.Checked then
    FPictures.Stop;
  FPictures.Clear;
  grdList.Invalidate;
  GetIcons;
end;

{ Export }

procedure TfrmMain.btnExportClick(Sender: TObject);
var
  Dlg: TfrmExport;
  Exporter: TVaultExport;
  Target, Report: string;
begin
  if not LeaveEntry then
    Exit;
  Exporter := nil;
  Dlg := TfrmExport.Create(nil);
  try
    Dlg.Prepare(FVault, @CheckCurrentPassword);
    if Dlg.ShowModal <> mrOk then
      Exit;
    Dlg.dlgSave.FileName := 'agneta-export' + ExportExtension[Dlg.ChosenFormat];
    // not beside the vault, as that folder may be synced
    Dlg.dlgSave.InitialDir := GetUserDir;
    if not PickFile(Dlg.dlgSave) then
      Exit;
    Target := Dlg.FileName;
    if FileExists(Target) and (Ask('Export', Format('%s is there already. Replace it?', [Target]), mtConfirmation, [mrYes, 'Replace', mrCancel]) <> mrYes) then
      Exit;
    Exporter := TVaultExport.Create(FVault, Dlg.ChosenFormat);
    Screen.Cursor := crHourGlass;
    try
      try
        Exporter.Save(Target, Dlg.chkFiles.Checked);
        WriteLog(Format('All of it was exported, not encrypted, to %s.', [Target]));
      except
        on E: Exception do
        begin
          FBar.Show('Nothing was exported. ' + E.Message, mtError, [], 'export');
          Exit;
        end;
      end;
    finally
      Screen.Cursor := crDefault;
    end;
    FBar.Hide('export');
    Report := Format('Entries written: %d. The file was read back and every one matches the vault.', [FVault.LiveCount]) + LineEnding + LineEnding + Target;
    if Exporter.Folder <> '' then
      Report := Report + LineEnding + LineEnding + Format('Attached files: %d, in %s', [Exporter.Files.Count, Exporter.Folder]);
    if Exporter.Problems.Count > 0 then
      Report := Report + LineEnding + LineEnding + 'These attached files could not be opened and are missing:' + LineEnding + Trim(Exporter.Problems.Text);
    Report := Report + LineEnding + LineEnding + 'All passwords are readable in there. Delete it once the other program has it.';
    if Exporter.Problems.Count > 0 then
      Ask('Export', Report, mtWarning, [mrOk])
    else
      Ask('Export', Report, mtInformation, [mrOk]);
  finally
    Exporter.Free;
    Dlg.Free;
  end;
end;

{ The list }

procedure TfrmMain.RefreshList;
var
  Entry: TVaultEntry;
  Find: string;
  I: integer;

// What is on a card or about a person; not the secrets, but for the last digits.
  function InFields: boolean;
  var
    Field: TEntryField;
  begin
    Result := (Entry.Kind = ekCard) and Entry[efCardNumber].EndsWith(Find);
    for Field in (CardFields + PersonFields) - SecretFields do
      Result := Result or (Pos(Find, UTF8LowerCase(Entry[Field])) > 0);
  end;

  function Fits: boolean;
  begin
    Result := (Find = '') or (Pos(Find, UTF8LowerCase(Entry[efName])) > 0) or (Pos(Find, UTF8LowerCase(Entry[efURL])) > 0) or
      (Pos(Find, UTF8LowerCase(Entry[efUsername])) > 0) or (Pos(Find, UTF8LowerCase(Entry[efGroup])) > 0) or ((Entry.Kind <> ekLogin) and
      (Pos(Find, UTF8LowerCase(Entry[efNotes])) > 0)) or InFields;
  end;

  function Before(A, B: TVaultEntry): boolean;
  begin
    if A.Favorite <> B.Favorite then
      Result := A.Favorite
    else
      Result := AnsiCompareText(A[efName], B[efName]) < 0;
  end;

begin
  Find := UTF8LowerCase(Trim(edtFind.Text));
  FShown := nil;
  FTrash := nil;
  FPicked := nil;
  for Entry in FVault.Entries do
    if (Entry.Deleted = '') and IsShown(Entry) and Fits then
    begin
      I := Length(FShown);
      while (I > 0) and Before(Entry, FShown[I - 1]) do
        Dec(I);
      Insert(Entry, FShown, I);
    end;
  grdList.RowCount := Length(FShown);
  grdList.Invalidate;
  if Length(FShown) = 1 then
    lblListInfo.Caption := '1 entry'
  else
    lblListInfo.Caption := Format('%d entries', [Length(FShown)]);
  lblNothing.Caption := NothingText;
  lblNothing.Visible := Length(FShown) = 0;
  grdList.Visible := Length(FShown) > 0;
end;

// By the choice above the list.
function TfrmMain.IsShown(Entry: TVaultEntry): boolean;
const
  Kinds: array[ksSites..ksPeople] of TEntryKind = (ekLogin, ekNote, ekCard, ekPerson);
begin
  Result := (FKindShown = ksAll) or (Entry.Kind = Kinds[FKindShown]);
end;

function TfrmMain.NothingText: string;
const
  What: array[TKindShown] of string = ('entry', 'login', 'note', 'bank card', 'person');
  Plural: array[TKindShown] of string = ('entries', 'logins', 'notes', 'bank cards', 'people');
begin
  if Trim(edtFind.Text) <> '' then
    Result := Format('No %s has "%s".', [What[FKindShown], Trim(edtFind.Text)])
  else
    Result := Format('No %s.', [Plural[FKindShown]]);
  // a new vault: where to begin
  if (FVault.Entries.Count = 0) and (Trim(edtFind.Text) = '') then
    Result := 'Nothing saved yet.' + LineEnding + LineEnding + 'Click the plus at the top to save your first login, ' +
      'or bring your passwords over with "Import from LastPass..." in the menu.';
end;

// The choice above the list: one of them is always on.
procedure TfrmMain.ShowKind(Kind: TKindShown);
var
  Button: TToggleBox;
  WasFilling: boolean;
begin
  FKindShown := Kind;
  WasFilling := FFilling;
  FFilling := True;
  for Button in [btnKindAll, btnKindSites, btnKindNotes, btnKindCards, btnKindPeople] do
  begin
    Button.Checked := Button.Tag = Ord(Kind);
    Button.Font.Bold := Button.Checked;
  end;
  FFilling := WasFilling;
  RefreshList;
end;

procedure TfrmMain.btnKindClick(Sender: TObject);
begin
  if FFilling or FLocked then
    Exit;
  ShowKind(TKindShown((Sender as TComponent).Tag));
end;

// The arrows go from one to the next, as with radio buttons.
procedure TfrmMain.KindKey(var Key: word);
const
  Step: array[boolean] of integer = (-1, 1);
var
  Button: TToggleBox;
  Place: integer;
begin
  if (Key = VK_DOWN) and (Length(FShown) > 0) then
  begin
    Key := 0;
    grdList.SetFocus;
  end;
  if not (Key in [VK_LEFT, VK_RIGHT]) then
    Exit;
  Place := EnsureRange(Ord(FKindShown) + Step[Key = VK_RIGHT], 0, Ord(High(TKindShown)));
  Key := 0;
  ShowKind(TKindShown(Place));
  for Button in [btnKindAll, btnKindSites, btnKindNotes, btnKindCards, btnKindPeople] do
    if Button.Checked then
      Button.SetFocus;
end;

procedure TfrmMain.btnClearFindClick(Sender: TObject);
begin
  edtFind.Text := '';
  edtFind.SetFocus;
end;

procedure TfrmMain.edtFindChange(Sender: TObject);
begin
  btnClearFind.Visible := edtFind.Text <> '';
  if not FLocked then
    RefreshList;
end;

procedure TfrmMain.edtFindKeyDown(Sender: TObject; var Key: word; Shift: TShiftState);
begin
  if (Key = VK_RETURN) and (Length(FShown) > 0) then
  begin
    Key := 0;
    OpenEntry(FShown[0], False);
  end
  else if (Key = VK_DOWN) and (Length(FShown) > 0) then
  begin
    Key := 0;
    grdList.SetFocus;
  end
  else if Key = VK_ESCAPE then
  begin
    Key := 0;
    edtFind.Text := '';
  end;
end;

const
  // between the buttons at the end of a row
  RowStep = 38;
  // of the digits at the end of a row
  CodeWidth = 170;

function TfrmMain.EntryAt(Grid: TDrawGrid; Row: integer): TVaultEntry;
begin
  Result := nil;
  if Grid = grdAudit then
  begin
    if (Row >= 0) and (Row <= High(FAudit)) then
      Result := FAudit[Row].Entry;
  end
  else if Grid = grdCodes then
  begin
    if (Row >= 0) and (Row <= High(FCodes)) then
      Result := FCodes[Row];
  end
  else if Grid = grdTrash then
  begin
    if (Row >= 0) and (Row <= High(FTrash)) then
      Result := FTrash[Row];
  end
  else if (Row >= 0) and (Row <= High(FShown)) then
    Result := FShown[Row];
end;

function TfrmMain.Line2Of(Grid: TDrawGrid; Row: integer): string;
var
  Days: integer;
  Entry: TVaultEntry;
begin
  if Grid = grdAudit then
    Exit(DescribeAudit(FAudit[Row]));
  Entry := EntryAt(Grid, Row);
  Result := '';
  if Grid = grdTrash then
  begin
    if Entry[efUsername] <> '' then
      Result := '  -  ' + Entry[efUsername];
    Days := FVault.DaysLeft(Entry);
    case Days of
      0: Exit('goes today' + Result);
      1: Exit('1 day left' + Result);
      else
        Exit(Format('%d days left', [Days]) + Result);
    end;
  end;
  Result := Entry[efUsername];
  if Entry.Kind = ekNote then
    Result := 'Note'
  else if Entry.Kind <> ekLogin then
    Result := KindDetail(Entry);
  if Entry[efGroup] <> '' then
    if Result = '' then
      Result := Entry[efGroup]
    else
      Result := Result + '  -  ' + Entry[efGroup];
end;

function TfrmMain.PartAt(Grid: TDrawGrid; Row, X: integer): TRowPart;
var
  Entry: TVaultEntry;
  FromRight, W: integer;
begin
  Entry := EntryAt(Grid, Row);
  if Entry = nil then
    Exit(rpNone);
  Result := rpRow;
  if Grid = grdTrash then
    Exit;
  if (Grid = grdCodes) and (X >= Grid.ClientWidth - Scale96ToForm(CodeWidth)) then
    Exit(rpCode);
  if (Grid <> grdCodes) and (Entry.Kind = ekLogin) and (Entry.Deleted = '') then
  begin
    FromRight := (Grid.ClientWidth - X - Scale96ToForm(6)) div Scale96ToForm(RowStep);
    if X >= Grid.ClientWidth - Scale96ToForm(6 + 3 * RowStep) then
    begin
      case FromRight of
        0: if HostOf(Entry[efURL]) <> '' then
            if Grid = grdAudit then
              Result := rpChange
            else
              Result := rpSite;
        1: if Entry[efPassword] <> '' then
            Result := rpPassword;
        2: if Entry[efUsername] <> '' then
            Result := rpUser;
      end;
      Exit;
    end;
  end;
  Grid.Canvas.Font.Assign(Grid.Font);
  W := Grid.Canvas.TextWidth(Line2Of(Grid, Row));
  Grid.Canvas.Font.Style := [fsBold];
  W := Max(W, Grid.Canvas.TextWidth(Entry.Title));
  X := X - Scale96ToForm(RowTextLeft);
  // the icon and the text next to it
  if (X >= -Scale96ToForm(RowTextLeft - 10)) and (X <= W + Scale96ToForm(4)) then
    Result := rpText;
end;

procedure TfrmMain.SetHover(Grid: TDrawGrid; Row: integer; Part: TRowPart);
const
  Hints: array[TRowPart] of string = ('', '', '', 'Copy the user name', 'Copy the password', 'Open the site',
    'Open the page where this password is changed', 'Copy the code');
begin
  if (Grid = FHoverGrid) and (Row = FHoverRow) and (Part = FHoverPart) then
    Exit;
  FHoverGrid := Grid;
  FHoverRow := Row;
  FHoverPart := Part;
  if Part in [rpNone, rpRow] then
    Grid.Cursor := crDefault
  else
    Grid.Cursor := crHandPoint;
  Application.CancelHint;
  Grid.Hint := Hints[Part];
  Grid.Invalidate;
end;

procedure TfrmMain.GridMouseMove(Sender: TObject; Shift: TShiftState; X, Y: integer);
var
  Grid: TDrawGrid;
  Row: integer;
begin
  Grid := Sender as TDrawGrid;
  Row := -1;
  if (Grid.RowCount > 0) and (Y >= 0) and (Y < Grid.GridHeight) then
    Row := Grid.MouseToCell(Point(X, Y)).Y;
  SetHover(Grid, Row, PartAt(Grid, Row, X));
end;

procedure TfrmMain.GridMouseLeave(Sender: TObject);
begin
  SetHover(Sender as TDrawGrid, -1, rpNone);
end;

// The wheel only scrolls. By itself the grid would choose another row.
procedure TfrmMain.GridMouseWheel(Sender: TObject; Shift: TShiftState; WheelDelta: integer; MousePos: TPoint; var Handled: boolean);
var
  Grid: TDrawGrid;
  P: TPoint;
begin
  Grid := Sender as TDrawGrid;
  Handled := True;
  if Grid.RowCount = 0 then
    Exit;
  Grid.TopRow := EnsureRange(Grid.TopRow - Sign(WheelDelta), 0, Max(0, Grid.RowCount - Grid.VisibleRowCount));
  P := Grid.ScreenToClient(Mouse.CursorPos);
  GridMouseMove(Grid, [], P.X, P.Y);
end;

// The text opens an entry, the icons do their one thing, and the rest of the
// row only selects it. A phone would open from the whole row.
procedure TfrmMain.GridMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: integer);
var
  Grid: TDrawGrid;
  Entry: TVaultEntry;
  Setup: TCodeSetup;
begin
  Grid := Sender as TDrawGrid;
  if Button <> mbLeft then
    Exit;
  GridMouseMove(Sender, Shift, X, Y);
  Entry := EntryAt(Grid, FHoverRow);
  // pressed on one row and let go on another is no click
  if (Entry = nil) or (Grid.Row <> FHoverRow) then
    Exit;
  case FHoverPart of
    rpText: OpenEntry(Entry, False);
    rpUser: CopyUserName(Entry[efUsername]);
    rpPassword: CopySecret(Entry[efPassword], 'Password');
    rpSite: VisitSite(Entry[efURL]);
    rpChange: OpenChangePage(Entry);
    rpCode: if ReadCodeSetup(Entry[efTOTP], Setup) then
        CopySecret(CodeNow(Setup), 'Code');
  end;
end;

procedure TfrmMain.GridDblClick(Sender: TObject);
var
  Entry: TVaultEntry;
begin
  Entry := EntryAt(Sender as TDrawGrid, FHoverRow);
  if (Entry <> nil) and (FHoverPart = rpRow) then
    OpenEntry(Entry, False);
end;

procedure TfrmMain.grdListDrawCell(Sender: TObject; aCol, aRow: integer; aRect: TRect; aState: TGridDrawState);
var
  Grid: TDrawGrid;
  ACanvas: TCanvas;
  Entry: TVaultEntry;
  Image, H, Right, IconTop, Side: integer;
  Hovered, Picked: boolean;
  Picture: TGraphic;

  procedure Action(Place: integer; Part: TRowPart; Icon: integer; const Value: string);
  var
    X, Pad: integer;
  begin
    if Value = '' then
      Exit;
    X := aRect.Right - Scale96ToForm(6 + Place * RowStep) - Scale96ToForm((RowStep + RowIcon) div 2);
    Pad := Scale96ToForm(6);
    if Hovered and (FHoverPart = Part) then
    begin
      ACanvas.Brush.Color := clBtnShadow;
      ACanvas.FillRect(X - Pad, IconTop - Pad, X + Scale96ToForm(RowIcon) + Pad, IconTop + Scale96ToForm(RowIcon) + Pad);
    end;
    imlIcons.DrawForControl(ACanvas, X, IconTop, Icon, RowIcon, Self);
  end;

begin
  Grid := Sender as TDrawGrid;
  Entry := EntryAt(Grid, aRow);
  if Entry = nil then
    Exit;
  ACanvas := Grid.Canvas;
  Hovered := (Grid = FHoverGrid) and (aRow = FHoverRow);
  ACanvas.Brush.Style := bsSolid;
  Picked := (Grid = grdTrash) and (aRow <= High(FPicked)) and FPicked[aRow];
  ACanvas.Brush.Color := RowColor(aRow, Picked, Hovered or ((gdSelected in aState) and Grid.Focused));
  ACanvas.FillRect(aRect);
  Image := KindIcon(Entry.Kind);
  if Picked then
    Image := icSave;
  H := Scale96ToForm(RowIcon);
  IconTop := (aRect.Top + aRect.Bottom - H) div 2;
  Picture := PictureOf(Entry);
  if (Picture <> nil) and not Picked then
  begin
    Side := Scale96ToForm(RowPicture);
    DrawSitePicture(ACanvas, Bounds(aRect.Left + Scale96ToForm(RowPictureLeft), (aRect.Top + aRect.Bottom - Side) div 2, Side, Side), Picture);
  end
  else
    imlIcons.DrawForControl(ACanvas, aRect.Left + Scale96ToForm(RowPictureLeft + (RowPicture - RowIcon) div 2), IconTop, Image, RowIcon, Self);
  Right := aRect.Right - Scale96ToForm(12);
  if Hovered and (Entry.Kind = ekLogin) and (Entry.Deleted = '') then
  begin
    if Grid = grdAudit then
      Action(0, rpChange, icGenerate, HostOf(Entry[efURL]))
    else
      Action(0, rpSite, icOpenSite, HostOf(Entry[efURL]));
    Action(1, rpPassword, icCopy, Entry[efPassword]);
    Action(2, rpUser, icLogin, Entry[efUsername]);
    Right := aRect.Right - Scale96ToForm(6 + 3 * RowStep);
  end
  else if Grid = grdAudit then
  begin
    // what this list is for, so it is there without the mouse
    Action(0, rpChange, icGenerate, HostOf(Entry[efURL]));
    Right := aRect.Right - Scale96ToForm(6 + RowStep);
  end
  else if Entry.Favorite and (Grid <> grdTrash) then
  begin
    Dec(Right, H);
    imlIcons.DrawForControl(ACanvas, Right, IconTop, icFavoriteFilled, RowIcon, Self);
    Dec(Right, Scale96ToForm(6));
  end;
  DrawRowText(Grid, aRect, Right, Entry.Title, Line2Of(Grid, aRow), Hovered and (FHoverPart = rpText));
end;

procedure TfrmMain.grdListKeyDown(Sender: TObject; var Key: word; Shift: TShiftState);
begin
  if (Key = VK_RETURN) and (grdList.Row >= 0) and (grdList.Row <= High(FShown)) then
  begin
    Key := 0;
    OpenEntry(FShown[grdList.Row], False);
  end;
end;

procedure TfrmMain.mnuTrashClick(Sender: TObject);
begin
  if FLocked then
    Exit;
  RefreshTrash;
  ShowPage(pgTrash);
  if grdTrash.CanFocus then
    grdTrash.SetFocus;
end;

{ The trash }

function TfrmMain.HasTrash: boolean;
begin
  Result := FVault.LiveCount < FVault.Entries.Count;
end;

procedure TfrmMain.RefreshTrash;
var
  Entry: TVaultEntry;
  I: integer;
begin
  FTrash := nil;
  for Entry in FVault.Entries do
    if Entry.Deleted <> '' then
    begin
      I := Length(FTrash);
      while (I > 0) and (Entry.Deleted > FTrash[I - 1].Deleted) do
        Dec(I);
      Insert(Entry, FTrash, I);
    end;
  FPicked := nil;
  SetLength(FPicked, Length(FTrash));
  FPickFrom := 0;
  grdTrash.RowCount := Length(FTrash);
  grdTrash.Visible := Length(FTrash) > 0;
  pnlTrashEmpty.Visible := Length(FTrash) = 0;
  btnEmptyTrash.Enabled := Length(FTrash) > 0;
  lblTrashInfo.Caption := Format('Entries in the trash are deleted for good after %d days.', [TrashDays]);
  imgTrash.ImageIndex := IfThen(Length(FTrash) > 0, icTrashFull, icTrashEmpty);
  ShowPicked;
end;

function TfrmMain.PickedCount: integer;
var
  B: boolean;
begin
  Result := 0;
  for B in FPicked do
    if B then
      Inc(Result);
end;

// Chooses the rows from one to the other and no more; none for -1.
procedure TfrmMain.Pick(First, Last: integer);
var
  I: integer;
begin
  for I := 0 to High(FPicked) do
    FPicked[I] := (First >= 0) and InRange(I, Min(First, Last), Max(First, Last));
  ShowPicked;
end;

// The buttons come up once something is chosen.
procedure TfrmMain.ShowPicked;
var
  N: integer;
begin
  N := PickedCount;
  pnlTrashBar.Visible := N > 0;
  if N > 1 then
    btnRestore.Caption := Format('Restore %d', [N])
  else
    btnRestore.Caption := 'Restore';
  grdTrash.Invalidate;
end;

// A click chooses a row, with Ctrl or on its picture it adds or takes off one.
procedure TfrmMain.grdTrashMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: integer);
var
  Row: integer;
begin
  if Button <> mbLeft then
    Exit;
  GridMouseMove(Sender, Shift, X, Y);
  Row := FHoverRow;
  if EntryAt(grdTrash, Row) = nil then
    Pick(-1, -1)
  else if ssShift in Shift then
    Pick(FPickFrom, Row)
  else
  begin
    FPickFrom := Row;
    if (ssCtrl in Shift) or (X < Scale96ToForm(RowTextLeft)) then
    begin
      FPicked[Row] := not FPicked[Row];
      ShowPicked;
    end
    else
      Pick(Row, Row);
  end;
end;

// A look at it before it is restored.
procedure TfrmMain.grdTrashDblClick(Sender: TObject);
var
  P: TPoint;
  Entry: TVaultEntry;
begin
  P := grdTrash.ScreenToClient(Mouse.CursorPos);
  GridMouseMove(grdTrash, [], P.X, P.Y);
  Entry := EntryAt(grdTrash, FHoverRow);
  if (Entry = nil) or (P.X < Scale96ToForm(RowTextLeft)) then
    Exit;
  OpenEntry(Entry, False);
  FFromTrash := True;
end;

procedure TfrmMain.grdTrashKeyDown(Sender: TObject; var Key: word; Shift: TShiftState);
var
  Row, Step: integer;
begin
  Row := grdTrash.Row;
  if (Row < 0) or (Row > High(FTrash)) then
    Exit;
  Step := 0;
  case Key of
    VK_UP: Step := -1;
    VK_DOWN: Step := 1;
    VK_PRIOR: Step := -grdTrash.VisibleRowCount;
    VK_NEXT: Step := grdTrash.VisibleRowCount;
    VK_HOME: Step := -Length(FTrash);
    VK_END: Step := Length(FTrash);
    VK_SPACE:
    begin
      FPickFrom := Row;
      FPicked[Row] := not FPicked[Row];
      ShowPicked;
    end;
    VK_A:
      if ssCtrl in Shift then
        Pick(0, High(FTrash));
    VK_RETURN, VK_DELETE:
    begin
      if PickedCount = 0 then
        Pick(Row, Row);
      if Key = VK_RETURN then
        btnRestoreClick(nil)
      else
        btnPurgeClick(nil);
    end;
    else
      Exit;
  end;
  Key := 0;
  if Step = 0 then
    Exit;
  Row := EnsureRange(Row + Step, 0, High(FTrash));
  grdTrash.Row := Row;
  if ssShift in Shift then
    Pick(FPickFrom, Row)
  else if not (ssCtrl in Shift) then
  begin
    FPickFrom := Row;
    Pick(Row, Row);
  end;
end;

procedure TfrmMain.btnRestoreClick(Sender: TObject);
begin
  ChangePicked(False);
end;

procedure TfrmMain.btnPurgeClick(Sender: TObject);
begin
  PurgePicked('Delete for good?', 'Delete for good');
end;

procedure TfrmMain.btnEmptyTrashClick(Sender: TObject);
begin
  Pick(0, High(FTrash));
  PurgePicked('Empty the trash?', 'Empty the trash');
  // not all of them stay chosen after a Cancel
  Pick(-1, -1);
end;

procedure TfrmMain.PurgePicked(const ATitle, AButton: string);
var
  What: string;
  I: integer;
begin
  if PickedCount = 0 then
    Exit;
  What := Format('These %d entries are', [PickedCount]);
  if PickedCount = 1 then
    for I := 0 to High(FPicked) do
      if FPicked[I] then
        What := Format('"%s" is', [FTrash[I].Title]);
  if Ask(ATitle, What + ' removed from the vault. This cannot be undone.' + LineEnding + LineEnding +
    Format('Backups from before still have the contents: the last %d, and one for each of the last %d days.', [BackupsKept, BackupDays]),
    mtWarning, [mrYes, AButton, mrCancel]) = mrYes then
    ChangePicked(True);
end;

// When it cannot be saved, the vault is as it was.
procedure TfrmMain.ChangePicked(ForGood: boolean);
var
  Before: TBytes;
  Seen, Done: string;
  WasUnsaved: boolean;
  I, N: integer;
begin
  N := PickedCount;
  if FLocked or (N = 0) then
    Exit;
  Before := FVault.Sealed;
  Seen := FVault.Seen;
  WasUnsaved := FUnsaved;
  for I := 0 to High(FTrash) do
    if FPicked[I] then
      if ForGood then
        FVault.Purge(FTrash[I])
      else
        FVault.Restore(FTrash[I]);
  FTrash := nil;
  FPicked := nil;
  if SaveVault then
  begin
    Done := 'restored';
    if ForGood then
      Done := 'deleted for good';
    if N = 1 then
      FToast.Show(Format('1 entry %s.', [Done]))
    else
      FToast.Show(Format('%d entries %s.', [N, Done]));
  end
  else
  begin
    FVault.TakeSealed(Before, Seen);
    FUnsaved := WasUnsaved;
  end;
  RefreshList;
  RefreshTrash;
  if grdTrash.CanFocus then
    grdTrash.SetFocus;
end;

procedure TfrmMain.mnuNewLoginClick(Sender: TObject);
var
  Entry: TVaultEntry;
begin
  if FLocked then
    Exit;
  Entry := TVaultEntry.Create;
  // the button at the top makes what the list is showing
  if (Sender = mnuNewNote) or (Sender = mnuAddNote) or ((Sender = btnAdd) and (FKindShown = ksNotes)) then
    Entry.Kind := ekNote
  else if (Sender = mnuNewCard) or (Sender = mnuAddCard) or ((Sender = btnAdd) and (FKindShown = ksCards)) then
    Entry.Kind := ekCard
  else if (Sender = mnuNewPerson) or (Sender = mnuAddPerson) or ((Sender = btnAdd) and (FKindShown = ksPeople)) then
    Entry.Kind := ekPerson;
  OpenEntry(Entry, True);
  edtName.SetFocus;
end;

// With every kind in the list the button asks which one to make.
procedure TfrmMain.btnAddClick(Sender: TObject);
var
  P: TPoint;
begin
  if FLocked then
    Exit;
  if FKindShown <> ksAll then
  begin
    mnuNewLoginClick(btnAdd);
    Exit;
  end;
  P := btnAdd.ClientToScreen(Point(0, btnAdd.Height));
  mnuAdd.PopUp(P.X, P.Y);
end;

{ An entry }

procedure TfrmMain.OpenEntry(Entry: TVaultEntry; IsNew: boolean);
const
  NewTitles: array[TEntryKind] of string = ('New login', 'New note', 'New bank card', 'New person');
var
  Other: TVaultEntry;
  Groups: TStringList;
  Fields: TKindFields;
  IsLogin: boolean;
  I: integer;
begin
  if FIsNew then
    FEntry.Free;
  FEntry := Entry;
  FIsNew := IsNew;
  FFromTrash := False;
  // a new one is in the list afterwards
  if IsNew and not IsShown(Entry) then
    ShowKind(ksAll);
  FFavorite := Entry.Favorite;
  IsLogin := Entry.Kind = ekLogin;
  Groups := TStringList.Create;
  FFilling := True;
  try
    Groups.Sorted := True;
    Groups.Duplicates := dupIgnore;
    for Other in FVault.Entries do
      if (Other.Deleted = '') and (Other[efGroup] <> '') then
        Groups.Add(Other[efGroup]);
    edtGroup.Items.Assign(Groups);
    // a note shows a field of a login only when it has something in it
    pnlUser.Visible := IsLogin or (Entry[efUsername] <> '');
    pnlPassword.Visible := IsLogin or (Entry[efPassword] <> '');
    pnlURL.Visible := IsLogin or (Entry[efURL] <> '');
    pnlSecret.Visible := IsLogin or (Entry[efTOTP] <> '');
    edtName.Text := Entry[efName];
    edtUser.Text := Entry[efUsername];
    edtPassword.Text := Entry[efPassword];
    edtURL.Text := Entry[efURL];
    edtSecret.Text := Entry[efTOTP];
    edtGroup.Text := Entry[efGroup];
    edtNotes.Text := Entry[efNotes];
    pnlNotes.Height := IfThen(Entry.Kind = ekNote, Scale96ToForm(360), Scale96ToForm(140));
    for Fields in FKindFields do
      Fields.Visible := Fields = FieldsOf(Entry);
    if FieldsOf(Entry) <> nil then
      FieldsOf(Entry).Load(Entry, IsNew);
  finally
    FFilling := False;
    Groups.Free;
  end;
  edtPassword.PasswordChar := '*';
  btnReveal.ImageIndex := icReveal;
  if Entry.Deleted <> '' then
    lblEntry.Caption := 'In the trash'
  else if IsNew then
    lblEntry.Caption := NewTitles[Entry.Kind]
  else
    lblEntry.Caption := Entry.Title;
  lblEntryInfo.Caption := '';
  if Entry.PasswordSet <> '' then
    lblEntryInfo.Caption := 'Password set ' + FormatDateTime('d mmm yyyy', UniversalTimeToLocal(StampToUtc(Entry.PasswordSet))) + LineEnding;
  // the phone signs in with it; the site is the first part of the line
  if Entry[efPasskey] <> '' then
    lblEntryInfo.Caption := lblEntryInfo.Caption + 'Passkey for ' + Copy(Entry[efPasskey], 1, Pos(' ', Entry[efPasskey] + ' ') - 1) + ', on the phone' + LineEnding;
  for I := 0 to High(Entry.Extra) do
    lblEntryInfo.Caption := lblEntryInfo.Caption + Entry.Extra[I].Name + ': ' + Entry.Extra[I].Value + LineEnding;
  btnFavorite.ImageIndex := IfThen(FFavorite, icFavoriteFilled, icFavorite);
  FEdited := False;
  btnSave.Enabled := False;
  ReadCode;
  ShowFiles;
  scrEntry.VertScrollBar.Position := 0;
  ShowPage(pgEntry);
  if (FToAdd <> nil) and not IsNew and (Entry.Deleted = '') then
    Application.QueueAsyncCall(@AskAddHere, 0);
end;

// The boxes of a card or a person, nil for the others.
function TfrmMain.FieldsOf(Entry: TVaultEntry): TKindFields;
begin
  Result := nil;
  if Entry.Kind in [ekCard, ekPerson] then
    Result := FKindFields[Entry.Kind];
end;

procedure TfrmMain.EntryEdited(Sender: TObject);
begin
  if FFilling then
    Exit;
  FEdited := True;
  btnSave.Enabled := True;
  if (Sender = edtName) and not FIsNew then
    lblEntry.Caption := edtName.Text;
  if Sender = edtSecret then
    ReadCode;
end;

// Puts what is on the screen into the vault and saves it.
// On failure the entry is as before and the boxes keep the changes. With
// KeepDraft the changed vault is kept too, sealed, for after the lock.
function TfrmMain.StoreEntry(KeepDraft: boolean): boolean;
var
  Before: TVaultEntry;
  WasNew, WasUnsaved: boolean;

  procedure Put(Field: TEntryField; const Text: string);
  begin
    if FIsNew then
      FEntry.Fill(Field, Text)
    else
      FEntry.Change(Field, Text);
  end;

begin
  // before a lock it is kept as it is
  if not KeepDraft and (FieldsOf(FEntry) <> nil) and (FieldsOf(FEntry).Problem <> '') then
  begin
    FToast.Show(FieldsOf(FEntry).Problem);
    Exit(False);
  end;
  WasNew := FIsNew;
  WasUnsaved := FUnsaved;
  Before := TVaultEntry.Create;
  try
    Before.CopyFrom(FEntry);
    if FieldsOf(FEntry) <> nil then
    begin
      if Trim(edtName.Text) = '' then
        edtName.Text := FieldsOf(FEntry).NameFromBoxes;
      FieldsOf(FEntry).Store(FEntry, not FIsNew);
    end;
    Put(efName, edtName.Text);
    Put(efUsername, edtUser.Text);
    Put(efPassword, edtPassword.Text);
    Put(efURL, edtURL.Text);
    Put(efTOTP, edtSecret.Text);
    Put(efGroup, edtGroup.Text);
    // a memo may come back with other line breaks; that alone is no change
    if AdjustLineBreaks(edtNotes.Text, tlbsLF) <> AdjustLineBreaks(FEntry[efNotes], tlbsLF) then
      Put(efNotes, edtNotes.Text);
    if FFavorite <> FEntry.Favorite then
    begin
      FEntry.Favorite := FFavorite;
      FEntry.Touch(FavoritePart);
    end;
    if FIsNew then
    begin
      if FEntry[efPassword] <> '' then
        FEntry.PasswordSet := FEntry.Created;
      FVault.Add(FEntry);
      FIsNew := False;
    end;
    Result := SaveVault;
    if Result then
    begin
      FEdited := False;
      btnSave.Enabled := False;
      // it is not new any more
      if WasNew then
        lblEntry.Caption := FEntry.Title;
      GetIcons;
    end
    else
    begin
      if KeepDraft then
      begin
        FDraft := FVault.Sealed;
        FDraftSeen := FVault.Seen;
      end;
      if WasNew then
      begin
        FVault.Entries.Extract(FEntry);
        FIsNew := True;
      end;
      FEntry.CopyFrom(Before);
      FUnsaved := WasUnsaved;
    end;
  finally
    Before.Free;
  end;
end;

procedure TfrmMain.btnSaveClick(Sender: TObject);
begin
  if FEdited and StoreEntry then
  begin
    FToast.Show('Saved.');
    RefreshList;
  end;
end;

// False when the user wants to stay.
function TfrmMain.LeaveEntry: boolean;
begin
  if not FEdited then
    Exit(True);
  case Ask('Unsaved changes', 'Save the changes to this entry?', mtConfirmation, [mrYes, 'Save', mrNo, 'Throw away', mrCancel]) of
    mrYes: Result := StoreEntry;
    mrNo:
    begin
      FEdited := False;
      Result := True;
    end;
    else
      Result := False;
  end;
end;

procedure TfrmMain.DropEntry;
begin
  if FFilesWin <> nil then
    FFilesWin.Drop;
  if FIsNew then
    FEntry.Free;
  FIsNew := False;
  FEntry := nil;
  FEdited := False;
  FHasCode := False;
end;

procedure TfrmMain.CloseEntry;
begin
  DropEntry;
  RefreshList;
  if FFromTrash then
    mnuTrashClick(nil)
  else
    ShowPage(pgList);
  FFromTrash := False;
end;

procedure TfrmMain.btnFavoriteClick(Sender: TObject);
begin
  FFavorite := not FFavorite;
  btnFavorite.ImageIndex := IfThen(FFavorite, icFavoriteFilled, icFavorite);
  EntryEdited(btnFavorite);
end;

procedure TfrmMain.btnCopyUserClick(Sender: TObject);
begin
  CopyUserName(edtUser.Text);
end;

procedure TfrmMain.CopyUserName(const AName: string);
begin
  Clipboard.AsText := AName;
  FToast.Show('User name copied.');
end;

procedure TfrmMain.btnCopyURLClick(Sender: TObject);
begin
  Clipboard.AsText := edtURL.Text;
  FToast.Show('Website copied.');
end;

// The copy buttons can be dragged into another program too. So can a hidden
// password once it is selected, as a visible one can by itself.
procedure TfrmMain.DragGetText(Sender: TObject; out AText: string);
begin
  AText := '';
  if Sender = dragUser then
    AText := edtUser.Text
  else if Sender = dragPassword then
    AText := edtPassword.Text
  else if (Sender = dragPasswordBox) and (edtPassword.PasswordChar <> #0) and (FSelected > 0) and (edtPassword.SelLength = FSelected) then
    AText := edtPassword.Text
  else if (Sender = dragCode) and FHasCode then
    AText := CodeNow(FCode)
  else if Sender = dragURL then
    AText := edtURL.Text
  else if Sender = dragGenerated then
    AText := edtPassGen.Text;
end;

procedure TfrmMain.edtPasswordMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: integer);
begin
  FSelected := edtPassword.SelLength;
end;

procedure TfrmMain.btnCopyPasswordClick(Sender: TObject);
begin
  CopySecret(edtPassword.Text, 'Password');
end;

procedure TfrmMain.btnCopyCodeClick(Sender: TObject);
begin
  if FHasCode then
    CopySecret(CodeNow(FCode), 'Code');
end;

procedure TfrmMain.CopyField(const AText, What: string; Secret: boolean);
begin
  if Secret then
    CopySecret(AText, What)
  else if AText <> '' then
  begin
    Clipboard.AsText := AText;
    FToast.Show(What + ' copied.');
  end;
end;

procedure TfrmMain.CopySecret(const Secret, What: string);
const
  {$IFDEF WINDOWS}
  HistoryHint = 'ExcludeClipboardContentFromMonitorProcessing';
  {$ELSE}
  HistoryHint = 'x-kde-passwordManagerHint';
  {$ENDIF}
  HintValue: string = 'secret';
begin
  if Secret = '' then
    Exit;
  Clipboard.AsText := Secret;
  // programs that keep what was copied leave it out then
  Clipboard.AddFormat(RegisterClipboardFormat(HistoryHint), HintValue[1], Length(HintValue));
  FCopied := Secret;
  FCopiedAt := GetTickCount64;
  FToast.Show(Format('%s copied, cleared in %d seconds.', [What, seClipSeconds.Value]));
end;

procedure TfrmMain.ClearCopied;
begin
  // something else copied since then is left alone
  if (FCopied <> '') and (Clipboard.AsText = FCopied) then
    Clipboard.AsText := '';
  FCopied := '';
end;

procedure TfrmMain.btnRevealClick(Sender: TObject);
begin
  if edtPassword.PasswordChar = #0 then
  begin
    edtPassword.PasswordChar := '*';
    btnReveal.ImageIndex := icReveal;
  end
  else
  begin
    edtPassword.PasswordChar := #0;
    btnReveal.ImageIndex := icHide;
  end;
end;

procedure TfrmMain.btnOpenSiteClick(Sender: TObject);
begin
  VisitSite(edtURL.Text);
end;

// Opens the page where a site lets its password be changed. A site that is in
// no list is asked for it.
procedure TfrmMain.OpenChangePage(Entry: TVaultEntry);
var
  Page: string;
begin
  Page := ApplePage(HostOf(Entry[efURL]));
  if Page <> '' then
  begin
    VisitSite(Page);
    Exit;
  end;
  if FPageThread <> nil then
    FPageThread.Forget;
  FToast.Show('Looking for the page on ' + HostOf(Entry[efURL]) + '...');
  FPageThread := TChangePageThread.Create([Entry[efURL]], @ChangePageFound);
end;

procedure TfrmMain.ChangePageFound(const Page: TFoundPage; StillToCome: integer);
begin
  FPageThread := nil;
  case Page.Kind of
    pkChange: ;
    pkAccount: FToast.Show('This is the account page. The password is changed from there.');
    pkReset: FToast.Show('Only the page for a forgotten password was found.');
    pkLogin: FToast.Show('Only the login page was found. Look for the account or security settings after that.');
    else
      FToast.Show('No page for it was found, so this is the site itself.');
  end;
  if Page.URL <> '' then
    VisitSite(Page.URL)
  else
    VisitSite(Page.Address);
end;

procedure TfrmMain.mnuChangePageClick(Sender: TObject);
begin
  if FEntry = nil then
    Exit;
  if HostOf(FEntry[efURL]) = '' then
    FToast.Show('This entry has no website.')
  else
    OpenChangePage(FEntry);
end;

procedure TfrmMain.VisitSite(const Address: string);
var
  URL: string;
begin
  URL := Trim(Address);
  if URL = '' then
    Exit;
  if Pos('://', URL) = 0 then
    URL := 'https://' + URL;
  if HostOf(URL) <> '' then
    OpenURL(URL)
  else
    FToast.Show('Only web addresses are opened.');
end;

procedure TfrmMain.ReadCode;
begin
  FHasCode := ReadCodeSetup(edtSecret.Text, FCode);
  pnlCode.Visible := FHasCode;
  PutInOrder([pnlName, FKindFields[ekCard], FKindFields[ekPerson], pnlUser, pnlPassword, pnlCode, pnlURL, pnlSecret, pnlGroup, pnlNotes, pnlFiles, lblEntryInfo]);
  if FHasCode then
    ShowCode;
end;

procedure TfrmMain.ShowCode;
var
  Code: string;
  Unix: int64;
begin
  Unix := DateTimeToUnix(Now, False);
  Code := CodeAt(FCode, Unix);
  Insert(' ', Code, Length(Code) div 2 + 1);
  lblCode.Caption := Code;
  tmrGlass.Enabled := True;
end;

procedure TfrmMain.pbxGlassPaint(Sender: TObject);
var
  Rest: double;
  Glass, Badge: integer;
begin
  if not FHasCode then
    Exit;
  Rest := SecondsLeft(FCode, DateTimeToUnix(Now, False)) - MilliSecondOf(Now) / 1000;
  Glass := Scale96ToForm(46);
  Badge := Scale96ToForm(22);
  DrawHourglass(pbxGlass.Canvas, Bounds(0, (pbxGlass.Height - Scale96ToForm(38)) div 2, Glass, Scale96ToForm(38)), Rest, FCode.Period, True);
  DrawSeconds(pbxGlass.Canvas, Bounds(Glass, (pbxGlass.Height - Badge) div 2, Scale96ToForm(32), Badge), Rest, FCode.Period);
end;

// Only runs while the glass is in sight; ShowCode starts it again.
procedure TfrmMain.tmrGlassTimer(Sender: TObject);
begin
  tmrGlass.Enabled := FHasCode and not FLocked and Visible and (WindowState <> wsMinimized) and (Screens.PageIndex = pgEntry.PageIndex);
  if tmrGlass.Enabled then
    pbxGlass.Invalidate;
end;

procedure AddItem(Parent: TMenuItem; const Text: string; ATag: integer; Handler: TNotifyEvent);
var
  Item: TMenuItem;
begin
  Item := NewItem(StringReplace(Text, '&', '&&', [rfReplaceAll]), 0, False, True, Handler, 0, '');
  Item.Tag := ATag;
  Parent.Add(Item);
end;

procedure TfrmMain.btnMoreClick(Sender: TObject);
var
  P: TPoint;
  I: integer;
begin
  mnuHistory.Clear;
  for I := High(FEntry.History) downto 0 do
    if (FieldsOf(FEntry) <> nil) and FieldsOf(FEntry).Has(FEntry.History[I].Field) then
      AddItem(mnuHistory, EarlierText(FEntry.History[I]) + ' (until ' + FormatDateTime('d mmm yyyy hh:nn', UniversalTimeToLocal(StampToUtc(FEntry.History[I].When))) +
        ')', I, @HistoryClick)
    else if FEntry.History[I].Field = FieldKeys[efPassword] then
      AddItem(mnuHistory, 'Copy the one used until ' + FormatDateTime('d mmm yyyy hh:nn', UniversalTimeToLocal(StampToUtc(FEntry.History[I].When))), I, @HistoryClick);
  mnuHistory.Caption := BoolToStr(FieldsOf(FEntry) <> nil, 'Earlier values', 'Earlier passwords');
  mnuHistory.Enabled := mnuHistory.Count > 0;
  mnuPrograms.Clear;
  for I := 0 to High(FEntry.Programs) do
    AddItem(mnuPrograms, 'Stop offering it in ' + ProgramShown(FEntry.Programs[I]), I, @ProgramClick);
  mnuPrograms.Enabled := mnuPrograms.Count > 0;
  // a card or a person is in no program, and has no password to change
  mnuPrograms.Visible := FieldsOf(FEntry) = nil;
  mnuChangePage.Visible := mnuPrograms.Visible;
  mnuDelete.Caption := BoolToStr(FEntry.Deleted <> '', 'Restore', 'Move to the trash');
  mnuDelete.ImageIndex := IfThen(FEntry.Deleted <> '', -1, icTrashEmpty);
  P := btnMore.ClientToScreen(Point(0, btnMore.Height));
  mnuEntry.PopUp(P.X, P.Y);
end;

procedure TfrmMain.HistoryClick(Sender: TObject);
begin
  if FEntry = nil then
    Exit;
  with FEntry.History[(Sender as TMenuItem).Tag] do
    CopySecret(ShownValue(FieldNamed(Field), Value), 'Earlier ' + LowerCase(FieldNames[FieldNamed(Field)]));
end;

procedure TfrmMain.ProgramClick(Sender: TObject);
begin
  if FEntry = nil then
    Exit;
  FEntry.RemoveProgram(FEntry.Programs[(Sender as TMenuItem).Tag]);
  SaveVault;
end;

procedure TfrmMain.mnuDeleteClick(Sender: TObject);
var
  Before: TVaultEntry;
  WasUnsaved: boolean;
begin
  if FEntry = nil then
    Exit;
  if FIsNew then
  begin
    CloseEntry;
    Exit;
  end;
  if not LeaveEntry then
    Exit;
  WasUnsaved := FUnsaved;
  Before := TVaultEntry.Create;
  try
    Before.CopyFrom(FEntry);
    if FEntry.Deleted <> '' then
      FVault.Restore(FEntry)
    else
      FVault.MoveToTrash(FEntry);
    // when it cannot be saved, the entry is as it was
    if not SaveVault then
    begin
      FEntry.CopyFrom(Before);
      FUnsaved := WasUnsaved;
      Exit;
    end;
  finally
    Before.Free;
  end;
  if FEntry.Deleted <> '' then
    FToast.Show(Format('Moved to the trash. It can be restored for %d days.', [TrashDays]))
  else
    FToast.Show('Restored.');
  CloseEntry;
end;

{ Attachments }

procedure TfrmMain.ShowFiles;
var
  I: integer;
begin
  lstFiles.Clear;
  for I := 0 to High(FEntry.Attachments) do
    lstFiles.Items.Add(Format('%s  (%s)', [FEntry.Attachments[I].Name, FileSizeText(FEntry.Attachments[I].Size)]));
  lblFiles.Caption := BoolToStr(lstFiles.Count > 0, 'Files', 'Files: drop files here');
  lstFiles.Visible := lstFiles.Count > 0;
  btnFilesView.Visible := lstFiles.Count > 1;
  btnFileRemove.Visible := lstFiles.Count > 0;
  // the big window follows a file that is added or taken off
  if (FFilesWin <> nil) and FFilesWin.Visible then
    if lstFiles.Count > 0 then
      ViewFiles(Max(0, Min(FViewAt, lstFiles.Count - 1)))
    else
      FFilesWin.Drop;
  if lstFiles.Count > 0 then
  begin
    lstFiles.ItemIndex := 0;
    pnlFiles.Height := pnlFilesTop.Height + Scale96ToForm(80);
  end
  else
    pnlFiles.Height := pnlFilesTop.Height;
end;

// The files that went in and were saved with the vault.
function TfrmMain.AttachFiles(const Names: array of string): TStringArray;
var
  Source: string;
  Added: TStringArray;
begin
  Result := nil;
  Added := nil;
  Screen.Cursor := crHourGlass;
  try
    for Source in Names do
    try
      FVault.Attach(FEntry, Source);
      Insert(Source, Added, Length(Added));
    except
      on E: Exception do
        FBar.Show(E.Message, mtError, [], 'attach');
    end;
  finally
    Screen.Cursor := crDefault;
  end;
  if Added = nil then
    Exit;
  FEdited := True;
  if StoreEntry then
  begin
    Result := Added;
    // from the menu of the file manager, the question about the originals follows
    if FToAdd <> nil then
    else if Length(Added) = 1 then
      FToast.Show('Attached. The original is still where it was.')
    else
      FToast.Show(Format('%d files attached. The originals are still where they were.', [Length(Added)]));
  end;
  ShowFiles;
end;

{ Add to Agneta Vault, from the menu of the file manager }

// The files wait for the vault to be open, then for a new entry or one that is
// opened.
procedure TfrmMain.OfferAdding;
var
  What: string;
begin
  if (FToAdd = nil) or FLocked then
    Exit;
  if Length(FToAdd) = 1 then
    What := '"' + ExtractFileName(FToAdd[0]) + '" is'
  else
    What := Format('%d files are', [Length(FToAdd)]);
  FBar.ShowQuestion(What + ' ready to go into the vault. Open an entry to add ' + BoolToStr(Length(FToAdd) = 1, 'it', 'them') + ' there, or make a new entry.', mtInformation,
    [mrYes, 'New entry', mrCancel, 'Cancel'], 'add');
  // an entry that is open already is asked about at once
  if (Screens.PageIndex = pgEntry.PageIndex) and (FEntry <> nil) and not FIsNew and (FEntry.Deleted = '') then
    Application.QueueAsyncCall(@AskAddHere, 0);
end;

procedure TfrmMain.AskAddHere(Data: PtrInt);
var
  What: string;
begin
  if (FToAdd = nil) or FLocked or DialogOpen or (Screens.PageIndex <> pgEntry.PageIndex) or (FEntry = nil) or FIsNew then
    Exit;
  if Length(FToAdd) = 1 then
    What := '"' + ExtractFileName(FToAdd[0]) + '"'
  else
    What := Format('the %d files', [Length(FToAdd)]);
  if Ask('Add to the vault', Format('Add %s to "%s"?', [What, FEntry.Title]), mtConfirmation, [mrYes, 'Add', mrCancel, 'Not here']) = mrYes then
    AddWaiting(0);
end;

// Into the entry that is open, a new one or one picked.
procedure TfrmMain.AddWaiting(Data: PtrInt);
var
  Added: TStringArray;
begin
  if (FToAdd = nil) or FLocked or (FEntry = nil) then
    Exit;
  FBar.Hide('add');
  try
    Added := AttachFiles(FToAdd);
  finally
    FToAdd := nil;
  end;
  if Added <> nil then
    OfferRemoval(Added);
end;

// Only a file the vault gives back the same, byte for byte, may go. Deleting
// it is not shredding it: on an SSD or a stick a copy can stay where the
// system cannot reach it.
procedure TfrmMain.OfferRemoval(const Files: TStringArray);
var
  Checked, Failed: TStringArray;
  Path, Sum, What: string;
  I: integer;
  Found: boolean;
begin
  Checked := nil;
  for Path in Files do
  try
    Sum := Sha256Hex(ReadFileBytes(Path, MaxAttachmentSize));
    Found := False;
    for I := 0 to High(FEntry.Attachments) do
      if FEntry.Attachments[I].Sha256 = Sum then
      begin
        // the same way it is read later, from the sealed file
        FVault.AttachmentData(FEntry, I);
        Found := True;
        Break;
      end;
    if Found then
      Insert(Path, Checked, Length(Checked));
  except
    // it is not offered then
  end;
  if Checked = nil then
  begin
    FToast.Show('Attached. The original is still where it was.');
    Exit;
  end;
  if Length(Checked) = 1 then
    What := Format('"%s" is sealed in the vault, and read back the same. Delete the original from this computer?', [ExtractFileName(Checked[0])])
  else
    What := Format('The %d files are sealed in the vault, and read back the same. Delete the originals from this computer?', [Length(Checked)]);
  if Ask('Delete the original', What + LineEnding + LineEnding +
    'It is deleted, not shredded: a copy can stay on the drive until the space is used again. A tool such as BleachBit can wipe the free space.',
    mtConfirmation, [mrYes, 'Delete', mrNo, 'Keep it']) <> mrYes then
  begin
    FToast.Show('Attached. The original is still where it was.');
    Exit;
  end;
  Failed := nil;
  for Path in Checked do
    if not DeleteFile(Path) then
      Insert(ExtractFileName(Path), Failed, Length(Failed));
  if Failed <> nil then
    FBar.Show('Could not delete ' + string.Join(', ', Failed) + '. It is in the vault all the same.', mtWarning, [], 'attach')
  else if Length(Checked) = 1 then
    FToast.Show('In the vault, and the original is deleted.')
  else
    FToast.Show('In the vault, and the originals are deleted.');
end;

// The entry in the menu of the file manager, for the program where it is now:
// a stick may be somewhere else each time.
function TfrmMain.FileMenu: TFileAssMenu;
begin
  if FFileMenu = nil then
  begin
    FFileMenu := TFileAssMenu.Create(Self);
    FFileMenu.Caption := 'Add to Agneta Vault';
    FFileMenu.ShowOn := [fmpFile];
    FFileMenu.ExecutablePath := ProgramFile;
    FFileMenu.Arguments := AddOption;
    FFileMenu.Hint := 'Seals the file in the Agneta vault';
    FFileMenu.MenuID := 'agneta.addtovault';
  end;
  Result := FFileMenu;
end;

procedure TfrmMain.chkFileMenuClick(Sender: TObject);
var
  Outcome: TFileAssResult;
begin
  if FFilling then
    Exit;
  if chkFileMenu.Checked then
    Outcome := FileMenu.Install
  else
    Outcome := FileMenu.Uninstall;
  if Outcome.Succeeded then
    Exit;
  FBar.Show(Outcome.Message, mtError, [], 'filemenu');
  FFilling := True;
  try
    chkFileMenu.Checked := FileMenu.GetStatus in [fasFullyRegistered, fasPartiallyRegistered];
  finally
    FFilling := False;
  end;
end;

procedure TfrmMain.btnFileAddClick(Sender: TObject);
begin
  if PickFile(dlgAttach) then
    AttachFiles(dlgAttach.Files.ToStringArray);
end;

// Files dropped anywhere on an open entry are attached to it. A vault still
// means to open that one, and text that came as a name is left alone.
procedure TfrmMain.FormDropFiles(Sender: TObject; const FileNames: array of string);
var
  Files: TStringArray;
  Path, Kind: string;
begin
  if FLocked or FLockDue or DialogOpen then
    Exit;
  Files := nil;
  for Path in FileNames do
  begin
    Kind := LowerCase(ExtractFileExt(Path));
    if FileExists(Path) and (Kind <> '.agneta') and ((Kind <> '.csv') or (Screens.PageIndex = pgEntry.PageIndex)) then
      Insert(Path, Files, Length(Files));
  end;
  if Files = nil then
    Exit;
  if (Screens.PageIndex = pgEntry.PageIndex) and (FEntry <> nil) then
    AttachFiles(Files)
  else
    FToast.Show('To attach a file, open an entry first and drop it there.');
  // the same drop arrives once more in OneCopyParameters
  FDropped := FileNames[0];
  FDroppedAt := GetTickCount64;
end;

// On Linux a box to type in takes drops itself, and would write the names of
// the files. So each one on the page hands files on and keeps text. A drop-down
// list is out of reach.
procedure TfrmMain.TakeDrops(Page: TWinControl);
var
  I: integer;
  Box: TControl;
  Target: TCrossDragDropTarget;
begin
  for I := 0 to Page.ControlCount - 1 do
  begin
    Box := Page.Controls[I];
    if Box is TCustomEdit then
    begin
      Target := TCrossDragDropTarget.Create(Self);
      Target.OnDropFiles := @BoxDropFiles;
      Target.OnDropText := @BoxDropText;
      Target.Control := Box;
    end
    else if Box is TWinControl then
      TakeDrops(TWinControl(Box));
  end;
end;

procedure TfrmMain.BoxDropFiles(Sender: TObject; AFiles: TStrings; X, Y: integer);
begin
  FormDropFiles(Sender, AFiles.ToStringArray);
end;

procedure TfrmMain.BoxDropText(Sender: TObject; const AText: string; X, Y: integer);
begin
  (TCrossDragDropTarget(Sender).Control as TCustomEdit).SelText := AText;
end;

procedure TfrmMain.btnFilesViewClick(Sender: TObject);
begin
  ViewFiles(Max(0, lstFiles.ItemIndex));
end;

procedure TfrmMain.lstFilesMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: integer);
var
  I: integer;
begin
  if Button <> mbLeft then
    Exit;
  I := lstFiles.ItemAtPos(Point(X, Y), True);
  if I >= 0 then
    ViewFiles(I);
end;

procedure TfrmMain.lstFilesKeyDown(Sender: TObject; var Key: word; Shift: TShiftState);
begin
  if (Key = VK_RETURN) and (lstFiles.ItemIndex >= 0) then
  begin
    ViewFiles(lstFiles.ItemIndex);
    Key := 0;
  end;
end;

procedure TfrmMain.ViewFiles(Start: integer);
begin
  if (FEntry = nil) or (Length(FEntry.Attachments) = 0) then
    Exit;
  if FFilesWin = nil then
    FFilesWin := TfrmFiles.Create(Self);
  FFilesWin.ShowFiles(Trim(edtName.Text), FEntry.Attachments, Start, @FileData, @SaveAttachment, @OpenAttachment, @RemoveAttachment);
end;

function TfrmMain.FileData(Index: integer): TBytes;
begin
  if (FEntry = nil) or (Index < 0) or (Index > High(FEntry.Attachments)) then
    raise EVaultError.Create('The file is no longer in this entry.');
  Result := FVault.AttachmentData(FEntry, Index);
end;

procedure TfrmMain.SaveAttachment(Index: integer);
var
  Data: TBytes;
begin
  if (FEntry = nil) or (Index < 0) or (Index > High(FEntry.Attachments)) then
    Exit;
  dlgSaveFile.FileName := ExtractFileName(FEntry.Attachments[Index].Name);
  if not PickFile(dlgSaveFile) then
    Exit;
  Data := nil;
  try
    try
      Data := FileData(Index);
      WriteFileSafely(dlgSaveFile.FileName, Data);
      FToast.Show('Saved. That copy is not encrypted.');
    except
      on E: Exception do
        Ask('Save', E.Message, mtError, [mrOk, 'OK']);
    end;
  finally
    if Data <> nil then
      FillChar(Data[0], Length(Data), 0);
  end;
end;

// The copy goes to a folder of its own that Agneta empties at the lock. On
// Linux that folder is in memory; elsewhere it is on the disk until then.
procedure TfrmMain.OpenAttachment(Index: integer);
var
  FileName, Folder, Message: string;
  Data: TBytes;
begin
  if (FEntry = nil) or (Index < 0) or (Index > High(FEntry.Attachments)) then
    Exit;
  FileName := ExtractFileName(StringReplace(FEntry.Attachments[Index].Name, '\', '/', [rfReplaceAll]));
  Message := Format('"%s" opens in the program your system has for it. That program can read it, and some programs keep a copy or a small picture of what they open.',
    [FileName]) + LineEnding + LineEnding + 'Agneta takes its own copy away when it locks.';
  {$IFNDEF LINUX}
  Message := Message + ' Until then the copy is on this computer''s disk, not encrypted.';
  {$ENDIF}
  if Ask('Open with another program', Message, mtConfirmation, [mrYes, 'Open', mrCancel, 'Cancel']) <> mrYes then
    Exit;
  if FEntry = nil then
    Exit;
  Data := nil;
  try
    try
      Data := FileData(Index);
      Folder := OpenFilesFolder + IntToHex(Random($7FFFFFFF), 8) + PathDelim;
      if not ForceDirectories(Folder) then
        raise EVaultError.Create('Agneta could not make a folder for the copy.');
      {$IFDEF UNIX}
      fpChmod(OpenFilesFolder, &700);
      {$ENDIF}
      WriteFileSafely(Folder + FileName, Data);
      if FOpenedFiles = nil then
        FOpenedFiles := TStringList.Create;
      FOpenedFiles.Add(Folder + FileName);
      if not OpenDocument(Folder + FileName) then
        Ask('Open with another program', 'No program on this computer opens this kind of file. Save it instead.', mtInformation, [mrOk, 'OK']);
    except
      on E: Exception do
        Ask('Open with another program', E.Message, mtError, [mrOk, 'OK']);
    end;
  finally
    if Data <> nil then
      FillChar(Data[0], Length(Data), 0);
  end;
end;

// Written over before it goes, and the folder too, with what an earlier run left.
procedure TfrmMain.DropOpenedFiles;
var
  Info: TSearchRec;
  Sub: TSearchRec;
  Path: string;

  procedure WipeFile(const FileName: string);
  var
    F: TFileStream;
    Zeros: array[0..65535] of byte;
    Left: int64;
  begin
    try
      F := TFileStream.Create(FileName, fmOpenReadWrite or fmShareDenyNone);
      try
        FillChar(Zeros, SizeOf(Zeros), 0);
        Left := F.Size;
        while Left > 0 do
        begin
          F.WriteBuffer(Zeros, Min(Left, SizeOf(Zeros)));
          Dec(Left, Min(Left, SizeOf(Zeros)));
        end;
      finally
        F.Free;
      end;
    except
      // a program may hold it open; it is deleted all the same
    end;
  end;

begin
  FreeAndNil(FOpenedFiles);
  if not DirectoryExists(OpenFilesFolder) then
    Exit;
  if FindFirst(OpenFilesFolder + '*', faDirectory, Info) = 0 then
  try
    repeat
      if (Info.Name = '.') or (Info.Name = '..') or ((Info.Attr and faDirectory) = 0) then
        Continue;
      Path := OpenFilesFolder + Info.Name + PathDelim;
      if FindFirst(Path + '*', faAnyFile, Sub) = 0 then
      try
        repeat
          if (Sub.Attr and faDirectory) = 0 then
          begin
            WipeFile(Path + Sub.Name);
            DeleteFile(Path + Sub.Name);
          end;
        until FindNext(Sub) <> 0;
      finally
        FindClose(Sub);
      end;
      RemoveDir(Path);
    until FindNext(Info) <> 0;
  finally
    FindClose(Info);
  end;
  RemoveDir(OpenFilesFolder);
end;

procedure TfrmMain.btnFileRemoveClick(Sender: TObject);
begin
  if lstFiles.ItemIndex >= 0 then
    RemoveAttachment(lstFiles.ItemIndex);
end;

// From the entry's list, or from the big window, where the file is in sight.
procedure TfrmMain.RemoveAttachment(Index: integer);
var
  Attachment: TAttachment;
  WasEdited: boolean;
begin
  if (Index < 0) or (Index > High(FEntry.Attachments)) then
    Exit;
  if Ask('File', Format('Remove "%s" from this entry?', [FEntry.Attachments[Index].Name]), mtConfirmation, [mrYes, 'Remove', mrCancel]) <> mrYes then
    Exit;
  Attachment := FEntry.Attachments[Index];
  WasEdited := FEdited;
  FVault.RemoveAttachment(FEntry, Index);
  FEdited := True;
  if not StoreEntry then
  begin
    FVault.PutBackAttachment(FEntry, Index, Attachment);
    FEdited := WasEdited;
  end;
  // the big window goes on with the file after it
  FViewAt := Index;
  ShowFiles;
  FViewAt := -1;
end;

{ The generator }

function TfrmMain.MakePassword: string;
begin
  Result := CreateRandomPassword(edtSpecialChars.Text, seChars.Value, chkPWGreUseChars.Checked, chkPWGsymbols.Checked, chkPWGnumbers.Checked,
    chkPWGupperCase.Checked, chkPWGlowerCase.Checked, chkPWGExcludeSimilar.Checked);
end;

procedure TfrmMain.mnuGeneratorClick(Sender: TObject);
begin
  if FLocked then
    Exit;
  FGenerateForEntry := False;
  btnPwGenClick(nil);
  ShowPage(pgGenerate);
  // GTK shows what is hidden before its page is
  btnUsePassword.Visible := False;
  ShowMade;
end;

procedure TfrmMain.btnNewPasswordClick(Sender: TObject);
begin
  FGenerateForEntry := True;
  btnUsePassword.Visible := True;
  btnPwGenClick(nil);
  ShowPage(pgGenerate);
  ShowMade;
end;

procedure TfrmMain.btnPwGenClick(Sender: TObject);
begin
  edtPassGen.Text := MakePassword;
end;

procedure TfrmMain.btnUsePasswordClick(Sender: TObject);
begin
  edtPassword.Text := edtPassGen.Text;
  EntryEdited(edtPassword);
  ShowPage(pgEntry);
end;

procedure TfrmMain.btnCopyGenClick(Sender: TObject);
begin
  CopySecret(edtPassGen.Text, 'Password');
  // one for an entry is kept there
  if FGenerateForEntry or (edtPassGen.Text = '') then
    Exit;
  KeepMade(edtPassGen.Text, Default(TLoginField));
  ShowMade;
end;

// Puts it into the vault before it is used anywhere, so it cannot get lost.
function TfrmMain.KeepMade(const APassword: string; const Field: TLoginField): boolean;
var
  Place: string;
  Window: TWindowInfo;
begin
  Place := SiteOf(Field.URL);
  if (Place = '') and (Field.Kind <> lfNone) then
  begin
    Window := ActiveWindow;
    Place := ProgramKey(Window.ProcessName, Window.ClassName);
  end;
  FVault.AddMade(APassword, Place);
  Result := SaveVault;
end;

procedure TfrmMain.ShowMade;
var
  N: integer;
begin
  N := Length(FVault.Made);
  if FGenerateForEntry then
    N := 0;
  lblMade.Visible := N > 0;
  grdMade.Visible := N > 0;
  grdMade.RowCount := N;
  grdMade.Height := N * grdMade.DefaultRowHeight;
  grdMade.Invalidate;
end;

procedure TfrmMain.grdMadeDrawCell(Sender: TObject; aCol, aRow: integer; aRect: TRect; aState: TGridDrawState);
var
  Made: TMadePassword;
  Entry: TVaultEntry;
  Title, Note: string;
  H: integer;
begin
  if FLocked or (aRow >= Length(FVault.Made)) then
    Exit;
  Made := FVault.Made[aRow];
  Title := HostOf(Made.Site);
  if Title = '' then
    Title := Made.Site;
  if Title = '' then
    Title := 'Copied';
  Entry := FVault.LoginWith(Made.Password);
  if Entry <> nil then
    Note := 'saved in ' + Entry.Title
  else
    Note := 'not saved in a login';
  grdMade.Canvas.Brush.Style := bsSolid;
  grdMade.Canvas.Brush.Color := RowColor(aRow, False, (gdSelected in aState) and grdMade.Focused);
  grdMade.Canvas.FillRect(aRect);
  H := Scale96ToForm(RowIcon);
  imlIcons.DrawForControl(grdMade.Canvas, aRect.Left + Scale96ToForm(RowPictureLeft + (RowPicture - RowIcon) div 2), (aRect.Top + aRect.Bottom - H) div
    2, icGenerate, RowIcon, Self);
  DrawRowText(grdMade, aRect, aRect.Right - Scale96ToForm(12), Title,
    FormatDateTime('d mmm yyyy hh:nn', UniversalTimeToLocal(StampToUtc(Made.When))) + '  -  ' + Note, False);
end;

procedure TfrmMain.grdMadeMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: integer);
begin
  AskMade(grdMade.MouseToCell(Point(X, Y)).Y);
end;

procedure TfrmMain.grdMadeKeyDown(Sender: TObject; var Key: word; Shift: TShiftState);
begin
  if Key <> VK_RETURN then
    Exit;
  Key := 0;
  AskMade(grdMade.Row);
end;

// The grid is as high as its rows, so it is the page that moves.
procedure TfrmMain.grdMadeMouseWheel(Sender: TObject; Shift: TShiftState; WheelDelta: integer; MousePos: TPoint; var Handled: boolean);
begin
  Handled := True;
  scrGenerate.VertScrollBar.Position := scrGenerate.VertScrollBar.Position - Sign(WheelDelta) * grdMade.DefaultRowHeight;
end;

// What to do with a generated password. Direct skips the question when a new
// login is all that can come of it.
procedure TfrmMain.AskMade(Index: integer; Direct: boolean);
var
  Entry: TVaultEntry;
  Host: string;
  P: TPoint;

  procedure Add(const Text: string; ATag: integer);
  begin
    AddItem(mnuMade.Items, Text, ATag, @MadeChosen);
  end;

begin
  if FLocked or (Index < 0) or (Index >= Length(FVault.Made)) then
    Exit;
  FMadeRow := Index;
  mnuMade.Items.Clear;
  Add('Copy', mtCopy);
  if FVault.LoginWith(FVault.Made[Index].Password) = nil then
  begin
    Add('Save as a new login...', mtNewLogin);
    Host := HostOf(FVault.Made[Index].Site);
    if Host <> '' then
      for Entry in FVault.Entries do
        if (Entry.Deleted = '') and (Entry.Kind = ekLogin) and (SiteScore(Host, HostOf(Entry[efURL])) > 0) then
          Add(Format('Put it into %s  (%s)...', [Entry.Title, Entry[efUsername]]), FVault.Entries.IndexOf(Entry));
  end;
  Add('Remove from this list', mtRemove);
  if Direct and (mnuMade.Items.Count = 3) then
    MadeChosen(mnuMade.Items[1])
  else
  begin
    P := grdMade.ClientToScreen(Point(Scale96ToForm(RowTextLeft), (Index + 1) * grdMade.DefaultRowHeight));
    mnuMade.PopUp(P.X, P.Y);
  end;
end;

// Nothing is stored yet: the entry opens with it, to be looked at and saved.
procedure TfrmMain.MadeChosen(Sender: TObject);
var
  Made: TMadePassword;
  Entry: TVaultEntry;
  What: integer;
begin
  What := (Sender as TMenuItem).Tag;
  if FLocked or (FMadeRow >= Length(FVault.Made)) then
    Exit;
  Made := FVault.Made[FMadeRow];
  case What of
    mtCopy: CopySecret(Made.Password, 'Password');
    mtRemove:
    begin
      Delete(FVault.Made, FMadeRow, 1);
      SaveVault;
      ShowMade;
    end;
    mtNewLogin:
    begin
      Entry := TVaultEntry.Create;
      Entry.Fill(efName, HostOf(Made.Site));
      if HostOf(Made.Site) <> '' then
        Entry.Fill(efURL, Made.Site)
      else
      begin
        Entry.Fill(efName, Made.Site);
        Entry.AddProgram(Made.Site);
      end;
      Entry.Fill(efPassword, Made.Password);
      OpenEntry(Entry, True);
      EntryEdited(nil);
      edtUser.SetFocus;
    end;
    else
      if What < FVault.Entries.Count then
      begin
        OpenEntry(FVault.Entries[What], False);
        edtPassword.Text := Made.Password;
        EntryEdited(edtPassword);
      end;
  end;
end;

procedure TfrmMain.edtPassGenChange(Sender: TObject);
begin
  lblStrength.Caption := StrengthText(edtPassGen.Text);
  pbStrength.Invalidate;
end;

procedure TfrmMain.edtPassGenGetCharAttrs(Sender: TObject; AIndex: integer; const AChar: string; var AColor: TColor; var AStyle: TFontStyles);
begin
  AColor := CharColor(AChar, AColor);
end;

procedure TfrmMain.edtSpecialCharsChange(Sender: TObject);
var
  Typed, Kept: string;
  C: char;
begin
  // each symbol once, and no letters, digits or spaces
  Typed := edtSpecialChars.Text;
  Kept := '';
  for C in Typed do
    if not (C in ['0'..'9', 'a'..'z', 'A'..'Z', #0..' ', #127..#255]) and (Pos(C, Kept) = 0) then
      Kept := Kept + C;
  if Kept <> Typed then
  begin
    edtSpecialChars.Text := Kept;
    edtSpecialChars.SelStart := Length(Kept);
  end;
end;

{ One-time codes }

procedure TfrmMain.btnHelpClick(Sender: TObject);
begin
  if Sender = btnHelpGenerate then
    Explain(htGenerator, btnHelpGenerate)
  else if Sender = btnHelpAudit then
    Explain(htAudit, btnHelpAudit)
  else
    Explain(htCodes, Sender as TControl);
end;

procedure TfrmMain.mnuCodesClick(Sender: TObject);
begin
  if FLocked then
    Exit;
  ShowCodes;
  ShowPage(pgCodes);
end;

procedure TfrmMain.ShowCodes;
var
  Entry: TVaultEntry;
  Setup: TCodeSetup;
  I: integer;
begin
  FCodes := nil;
  for Entry in FVault.Entries do
    if (Entry.Deleted = '') and ReadCodeSetup(Entry[efTOTP], Setup) then
    begin
      I := 0;
      while (I < Length(FCodes)) and (CompareText(FCodes[I].Title, Entry.Title) <= 0) do
        Inc(I);
      Insert(Entry, FCodes, I);
    end;
  grdCodes.RowCount := Length(FCodes);
  grdCodes.Invalidate;
  if FCodes = nil then
    lblCodesInfo.Caption := 'None yet. When a site shows a QR code for an authenticator app, leave it on the screen and scan it here.'
  else
    lblCodesInfo.Caption := 'Click the digits to copy them.';
end;

// The digits at the end, with a pie that says how long they are good for.
procedure TfrmMain.grdCodesDrawCell(Sender: TObject; aCol, aRow: integer; aRect: TRect; aState: TGridDrawState);
var
  C: TCanvas;
  Entry: TVaultEntry;
  Setup: TCodeSetup;
  Picture: TGraphic;
  Code: string;
  Unix: int64;
  Rest, X, Y, Side: integer;
  Hovered: boolean;
begin
  Entry := EntryAt(grdCodes, aRow);
  if (Entry = nil) or not ReadCodeSetup(Entry[efTOTP], Setup) then
    Exit;
  C := grdCodes.Canvas;
  Hovered := (grdCodes = FHoverGrid) and (aRow = FHoverRow);
  C.Brush.Style := bsSolid;
  C.Brush.Color := RowColor(aRow, False, Hovered);
  C.FillRect(aRect);
  Side := Scale96ToForm(RowPicture);
  Picture := PictureOf(Entry);
  X := aRect.Left + Scale96ToForm(RowPictureLeft);
  Y := (aRect.Top + aRect.Bottom - Side) div 2;
  if Picture <> nil then
    DrawSitePicture(C, Bounds(X, Y, Side, Side), Picture)
  else
    imlIcons.DrawForControl(C, X + (Side - Scale96ToForm(RowIcon)) div 2, Y + (Side - Scale96ToForm(RowIcon)) div 2, icCodes, RowIcon, Self);
  DrawRowText(grdCodes, aRect, aRect.Right - Scale96ToForm(CodeWidth), Entry.Title, Entry[efUsername], Hovered and (FHoverPart = rpText));

  Unix := DateTimeToUnix(Now, False);
  Rest := SecondsLeft(Setup, Unix);
  Code := CodeAt(Setup, Unix);
  Insert(' ', Code, Length(Code) div 2 + 1);
  C.Brush.Style := bsClear;
  C.Font.Assign(grdCodes.Font);
  C.Font.Height := -Scale96ToForm(24);
  C.Font.Style := [fsBold];
  C.Font.Color := clWindowText;
  // about to change
  if Rest <= 5 then
    C.Font.Color := RGBToColor(214, 69, 65)
  else if Hovered and (FHoverPart = rpCode) then
    C.Font.Color := clHighlight;
  Side := Scale96ToForm(26);
  X := aRect.Right - Side - Scale96ToForm(10);
  C.TextOut(X - Scale96ToForm(10) - C.TextWidth(Code), (aRect.Top + aRect.Bottom - C.TextHeight(Code)) div 2, Code);
  DrawHourglass(C, Bounds(X, (aRect.Top + aRect.Bottom - Side) div 2, Side, Side), Rest, Setup.Period, False);
end;

// When this window is in front of the code it steps aside for a moment.
function TfrmMain.ScanScreen: TStringArray;
const
  Aside = 400;
var
  Start: QWord;
begin
  // reading a large screen takes a moment
  Screen.Cursor := crHourGlass;
  try
    Result := CodesOnScreen(TRect.Empty);
  finally
    Screen.Cursor := crDefault;
  end;
  if Result <> nil then
    Exit;
  Inc(FDialogs);
  try
    FPlace := BoundsRect;
    FPlace.Offset(-FFrame.X, -FFrame.Y);
    Hide;
    Start := GetTickCount64;
    repeat
      Application.ProcessMessages;
      Sleep(20);
    until GetTickCount64 - Start > Aside;
    Result := CodesOnScreen(TRect.Empty);
    // in the size it had
    mnuTrayOpenClick(nil);
  finally
    Dec(FDialogs);
  end;
  if FLockDue then
    Result := nil;
end;

procedure TfrmMain.btnScanCodesClick(Sender: TObject);
begin
  AddCodes(string.Join(LineEnding, ScanScreen));
end;

procedure TfrmMain.btnScanSecretClick(Sender: TObject);
var
  Found: TCodeLabels;
  Skipped: integer;
begin
  Found := ReadCodeList(string.Join(LineEnding, ScanScreen), Skipped);
  if FLocked or FLockDue then
    Exit;
  if Found = nil then
    FToast.Show('No QR code for one-time codes was seen. It has to be on the screen, uncovered.')
  else if Length(Found) > 1 then
    FToast.Show('There is more than one code. Scan them on the One-time codes page, in the menu.')
  else
    edtSecret.Text := Found[0].Setup;
end;

procedure TfrmMain.btnFileCodesClick(Sender: TObject);
const
  MostBytes = 20 * 1024 * 1024;
var
  Content: TStringStream;
  Found: TStringArray;
begin
  if not PickFile(dlgCodes) or FLocked then
    Exit;
  Found := CodesInFile(dlgCodes.FileName);
  if Found <> nil then
  begin
    AddCodes(string.Join(LineEnding, Found));
    Exit;
  end;
  Content := TStringStream.Create('');
  try
    try
      if FileSizeUtf8(dlgCodes.FileName) <= MostBytes then
        Content.LoadFromFile(dlgCodes.FileName);
    except
      on E: Exception do
      begin
        Ask('One-time codes', E.Message, mtError, [mrOk]);
        Exit;
      end;
    end;
    AddCodes(Content.DataString);
  finally
    Content.Free;
  end;
end;

// Says where they go, and puts them there after a yes.
procedure TfrmMain.AddCodes(const Source: string);
var
  Found: TCodeLabels;
  Item: TCodeLabel;
  Homes: TCodeHomes;
  Entry: TVaultEntry;
  Skipped, Known, Fresh: integer;
  Report: string;
begin
  if FLocked or FLockDue then
    Exit;
  try
    Found := ReadCodeList(Source, Skipped);
  except
    on E: ECodesLocked do
    begin
      Ask('One-time codes', E.Message, mtInformation, [mrOk]);
      Exit;
    end;
  end;
  Known := DropKnownCodes(FVault, Found);
  if Found = nil then
  begin
    if Known > 0 then
      FToast.Show('That is here already.')
    else if Skipped > 0 then
      FToast.Show('Agneta cannot make this kind of code.')
    else
      FToast.Show('No QR code for one-time codes was seen. It has to be on the screen, uncovered.');
    Exit;
  end;
  Homes := HomesOf(FVault, Found);
  Fresh := 0;
  for Entry in Homes do
    if Entry = nil then
      Inc(Fresh);
  Item := Found[0];
  if Length(Found) > 1 then
    Report := Format('%d codes: %d for logins that are here, %d as new entries.', [Length(Found), Length(Found) - Fresh, Fresh])
  else if Fresh = 0 then
    Report := Format('The code for %s goes into your login %s.', [Item.Account, Homes[0].Title])
  else
    Report := Format('The code of %s for %s becomes a new entry. To have it in a login that is here, open that one and scan there.', [Item.Issuer, Item.Account]);
  if Skipped > 0 then
    Report := Report + LineEnding + LineEnding + Format('%d are of a kind Agneta cannot make and are left out.', [Skipped]);
  if Ask('One-time codes', Report, mtConfirmation, [mrYes, 'Add', mrCancel]) <> mrYes then
    Exit;
  StoreCodes(FVault, Found, Homes);
  if SaveVault then
    FToast.Show('Added.');
  RefreshList;
  ShowCodes;
end;

{ The audit }

procedure TfrmMain.mnuAuditClick(Sender: TObject);
begin
  if FLocked then
    Exit;
  FAudit := AuditPasswords(FVault, seMaxAge.Value * 365);
  grdAudit.RowCount := Length(FAudit);
  grdAudit.Invalidate;
  if Length(FAudit) = 0 then
    lblAuditInfo.Caption := 'No password needs attention.'
  else
    lblAuditInfo.Caption := Format('%d passwords should be changed, the most urgent first. ' + 'Imported passwords have no known age, as the export has no dates.',
      [Length(FAudit)]);
  ShowPage(pgAudit);
end;

procedure TfrmMain.pbStrengthPaint(Sender: TObject);
begin
  DrawStrength(pbStrength, edtPassGen.Text);
end;

procedure TfrmMain.btnLeakSiteClick(Sender: TObject);
var
  Addresses: TStringList;
  Entry: TVaultEntry;
  Dlg: TfrmLeaks;
  S: string;
begin
  Addresses := TStringList.Create;
  try
    Addresses.Sorted := True;
    Addresses.Duplicates := dupIgnore;
    for Entry in FVault.Entries do
    begin
      S := LowerCase(Trim(Entry[efUsername]));
      if (Entry.Deleted = '') and LooksLikeAddress(S) then
        Addresses.Add(S);
    end;
    if Addresses.Count = 0 then
    begin
      FToast.Show('No user name is an email address.');
      Exit;
    end;
    Dlg := TfrmLeaks.Create(nil);
    try
      Dlg.Load(Addresses, FVault.Lookups);
      Dlg.ShowModal;
      if Dlg.Changed then
      begin
        Dlg.Save(FVault.Lookups);
        SaveVault;
      end;
    finally
      Dlg.Free;
    end;
  finally
    Addresses.Free;
  end;
end;

{ Settings and hotkeys }

procedure TfrmMain.mnuSettingsClick(Sender: TObject);
begin
  if FLocked then
    Exit;
  FFilling := True;
  try
    chkAutostart.Checked := StartsWithDesktop;
    chkAssociate.Checked := FileAss.GetRegistrationStatus = fasFullyRegistered;
    // from a stick: start when it goes in; files cannot open with a program
    // that is gone when the stick is
    if RunsFromStick then
      chkAutostart.Caption := 'Start Agneta when this USB stick is plugged in, in the tray';
    chkAssociate.Visible := not RunsFromStick;
    chkFileMenu.Checked := FileMenu.GetStatus in [fasFullyRegistered, fasPartiallyRegistered];
    chkKeyAtOnce.Visible := SecurityKeyCount(FVault.Lock) > 0;
    chkFileMenu.Visible := FileMenu.GetStatus <> fasUnavailable;
    chkAutostart.Visible := CanStartWithDesktop;
  finally
    FFilling := False;
  end;
  ShowPage(pgSettings);
end;

procedure TfrmMain.chkAutostartClick(Sender: TObject);
begin
  if FFilling then
    Exit;
  try
    SetStartsWithDesktop(chkAutostart.Checked);
  except
    on E: Exception do
    begin
      FBar.Show(E.Message, mtError, [], 'autostart');
      Exit;
    end;
  end;
  if chkAutostart.Checked and RunsFromStick then
    TellAboutMounting;
end;

function TfrmMain.Bystander: boolean;
begin
  Result := (OneCopy.Role = firSecondary) or FVaultTaken;
end;

// Agneta can start from the stick only once the desktop has opened it.
procedure TfrmMain.TellAboutMounting;
var
  Settings: string;
begin
  if SticksMount(Settings) then
  begin
    if Settings <> '' then
      FBar.Show(Settings, mtInformation, [], 'autostart');
    Exit;
  end;
  if Ask('Start from the stick', 'This desktop does not open USB sticks by itself, so Agneta cannot start when this one is plugged in. ' +
    'Turn on automatic mounting of USB sticks?', mtConfirmation, [mrYes, 'Turn it on', mrCancel]) <> mrYes then
    Exit;
  if not LetSticksMount then
    FBar.Show('The setting could not be changed. Look in the desktop''s settings for removable drives, "mount automatically".', mtWarning, [], 'autostart');
end;

procedure TfrmMain.chkAssociateClick(Sender: TObject);
var
  Outcome: TFileAssResult;
begin
  if FFilling then
    Exit;
  if chkAssociate.Checked then
    Outcome := FileAss.RegisterAll
  else
    Outcome := FileAss.UnregisterAll;
  if not Outcome.Succeeded then
    FBar.Show(Outcome.Message, mtError, [], 'associate');
end;

{ One copy }

procedure TfrmMain.OneCopyParameters(Sender: TObject; Parameters: TStrings; const WorkingDirectory: utf8string; Initial: boolean);
var
  I: integer;
  Path: string;
begin
  if Parameters.IndexOf(AddOption) >= 0 then
  begin
    FToAdd := nil;
    for I := 0 to Parameters.Count - 1 do
      if Copy(Parameters[I], 1, 1) <> '-' then
      begin
        Path := Parameters[I];
        if not FilenameIsAbsolute(Path) then
          Path := ExpandFileName(AppendPathDelim(WorkingDirectory) + Path);
        if FileExists(Path) and not DirectoryExists(Path) then
          Insert(Path, FToAdd, Length(FToAdd));
      end;
    mnuTrayOpenClick(nil);
    if FToAdd = nil then
      Exit;
    if FLocked then
      FBar.Show('Unlock Agneta to put the file in the vault.', mtInformation, [], 'add')
    else
      OfferAdding;
    Exit;
  end;
  Path := '';
  for I := 0 to Parameters.Count - 1 do
    if (Path = '') and (Copy(Parameters[I], 1, 1) <> '-') then
      Path := Parameters[I];
  // started again in the tray, as by the stick or the login, it stays there
  if not Initial and (Parameters.IndexOf(TrayOption) < 0) then
    mnuTrayOpenClick(nil);
  if Path = '' then
    Exit;
  // the entry below an open question has to stay
  if DialogOpen then
    Exit;
  if not FilenameIsAbsolute(Path) then
    Path := ExpandFileName(AppendPathDelim(WorkingDirectory) + Path);
  if (FDropped <> '') and (Path = FDropped) and (GetTickCount64 - FDroppedAt < 2000) then
  begin
    FDropped := '';
    Exit;
  end;
  // Text dropped on the window comes in here as well. It may be a password,
  // so it is never shown.
  if not FileExists(Path) then
    Exit;
  if LowerCase(ExtractFileExt(Path)) = '.csv' then
    ImportFile(Path)
  else
    OpenVaultFile(Path);
end;

// Another vault stays open until Agneta is quit; the next start opens the one
// beside the program again.
procedure TfrmMain.OpenVaultFile(const FileName: string);
begin
  if SameFileName(FileName, FVaultFile) then
    Exit;
  if Ask('Vault', Format('Open the vault %s instead of the present one?', [FileName]), mtConfirmation, [mrYes, 'Open', mrCancel]) <> mrYes then
    Exit;
  LockVault(nil);
  if not FLocked then
    Exit;
  if FDraft <> nil then
  begin
    // they belong to this vault and would be lost in another
    FBar.Show('This vault has unsaved changes. Unlock it and let it save before you open another vault.', mtWarning, [], 'draft');
    Exit;
  end;
  StopCalls;
  FreeAndNil(FPhones);
  FVaultFile := FileName;
  FPhones := TPeers.Create(ExtractFilePath(FVaultFile));
  FVault.Free;
  FVault := TVault.Create(FVaultFile);
  FEye.Path := FVaultFile;
  ShowLock;
end;

procedure TfrmMain.btnBackupsClick(Sender: TObject);
begin
  if DirectoryExists(FVault.BackupDir) then
    OpenDocument(FVault.BackupDir)
  else
    FToast.Show('There are no backups yet.');
end;

procedure TfrmMain.HotkeyChange(Sender: TObject);
begin
  if FHotkeysReady then
    RegHotKeys;
end;

procedure TfrmMain.FormDeactivate(Sender: TObject);
begin
  if ActiveControl is HotKeyBox.THotKey then
    HotkeyChange(nil);
end;

procedure TfrmMain.RegHotKeys;
var
  Failed: string;
  Taken: array of TShortCut;

  procedure Add(Key: THIDHotkey; Box: HotKeyBox.THotKey);
  var
    Other: TShortCut;
  begin
    if Box.HotKey = 0 then
      Exit;
    for Other in Taken do
      if Other = Box.HotKey then
      begin
        Failed := Failed + ShortCutToText(Box.HotKey) + ' is there twice.' + LineEnding;
        Exit;
      end;
    Insert(Box.HotKey, Taken, 0);
    Key.ShortCut := Box.HotKey;
    if not Key.RegisterHotkey then
      Failed := Failed + ShortCutToText(Box.HotKey) + ': ' + Key.LastError + LineEnding;
  end;

begin
  UnRegHotKeys(nil);
  Failed := '';
  Taken := nil;
  Add(keyFindLogin, hkFindLogin);
  Add(keyTypePassword, hkTypePassword);
  Add(keyNewPassword, hkNewPassword);
  Add(keyTypeNew, hkTypeNew);
  if Failed = '' then
    lblHotkeyInfo.Caption := 'Click a box and press the keys. Backspace clears a hotkey.'
  else
    lblHotkeyInfo.Caption := 'Not available: ' + Trim(Failed);
end;

procedure TfrmMain.UnRegHotKeys(Sender: TObject);
var
  Key: THIDHotkey;
begin
  for Key in [keyFindLogin, keyTypePassword, keyNewPassword, keyTypeNew] do
    Key.UnregisterHotkey;
end;

procedure TfrmMain.HKNuser(Sender: TObject);
begin
  FindLogin;
end;

// Types the password of the login chosen in the assistant where the caret is.
procedure TfrmMain.HKNpass(Sender: TObject);
var
  Window: TWindowHandle;
  Entry: TVaultEntry;
begin
  if not frmAutoInput.Visible or (ActiveWindow.ProcessID = GetProcessID) then
    Exit;
  Window := WindowNow;
  Entry := frmAutoInput.SelectedEntry;
  if Entry = nil then
    Exit;
  if ActiveWindow.ProcessID <> FFoundIn then
  begin
    FToast.Show('That is not the program the login was looked up for, so nothing was typed. Click the box and try again.');
    Exit;
  end;
  Sleep(250);  // the hotkey's own modifiers have to come up first
  Inc(FDialogs);  // keeps the entry until the typing is done
  try
    FTyper.TypeText(Entry[efPassword], Window);
  finally
    Dec(FDialogs);
  end;
  RememberProgram(Entry);
end;

procedure TfrmMain.HKNnewPass(Sender: TObject);
begin
  if FNewPassword <> '' then
    Exit;   // a held key repeats
  FNewPassword := MakePassword;
  FNewPasswordAt := GetTickCount64;
  TrayIcon1.BalloonTitle := 'New password ready';
  TrayIcon1.BalloonHint := Format('%s types it. It is kept for %d seconds.', [ShortCutToText(hkTypeNew.HotKey), NewPasswordSeconds]);
  TrayIcon1.ShowBalloonHint;
end;

procedure TfrmMain.HKNtypeNewPass(Sender: TObject);
var
  Window: TWindowHandle;
  Field: TLoginField;
begin
  if FNewPassword = '' then
    Exit;
  Window := WindowNow;
  if not FLocked then
  begin
    Field := Default(TLoginField);
    if FWatch <> nil then
      Field := FWatch.Current;
    KeepMade(FNewPassword, Field);
  end;
  Sleep(250);
  FTyper.TypeText(FNewPassword, Window);
end;

{ The assistant }

// Opens the assistant beside the active window.
procedure TfrmMain.FindLogin;
var
  Target: TWindowInfo;
  Field: TLoginField;
  Row: TPopupRow;
  First: TStringArray;
begin
  FOffers.Clear;
  if DialogOpen then
    Exit;
  Target := ActiveWindow;
  if Target.ProcessID = GetProcessID then
    Exit;
  Field := Default(TLoginField);
  if FWatch <> nil then
    Field := FWatch.Current;
  // the last box may be in another program
  if longword(Field.ProcessID) <> Target.ProcessID then
    Field := Default(TLoginField);
  if not UnlockNear(Target.Rect) then
    Exit;
  // the assistant takes the place of the small list
  FPopup.Hide;
  FWindowOffer := False;
  FLastWindow := Target.Handle;
  FLastTitle := Target.Title;
  FFoundIn := Target.ProcessID;
  FProgram := ProgramKey(Target.ProcessName, Target.ClassName);
  FFoundTitle := Target.Title;
  FFoundWindow := Target.Handle;
  First := nil;
  for Row in LoginsFor(FVault, Field, FProgram) do
    Insert(Row.ID, First, Length(First));
  frmAutoInput.ShowFor(Target.Title, Target.Rect, First);
end;

// All zero when it is not known.
function TfrmMain.ActiveWindow: TWindowInfo;
var
  Wnd: TWindowHandle;
begin
  Result := Default(TWindowInfo);
  if WindowMgr = nil then
    Exit;
  Wnd := WindowNow;
  if (Wnd = 0) or not WindowMgr.GetWindowInfo(Wnd, Result) then
    Result := Default(TWindowInfo);
end;

procedure TfrmMain.RememberProgram(Entry: TVaultEntry);
var
  Added: boolean;
begin
  Added := Entry.AddProgram(FProgram);
  // and the window, to offer it there by itself the next time
  if Entry.AddProgram(WindowMark(FProgram, FFoundTitle)) then
    Added := True;
  if Added then
    SaveVault;
end;

function TfrmMain.WindowClosed(Wnd: TWindowHandle): boolean;
  {$IFDEF DARWIN}
var
  Info: TWindowInfo;
  {$ENDIF}
begin
  {$IFDEF DARWIN}
  Result := (WindowMgr <> nil) and not WindowMgr.GetWindowInfo(Wnd, Info);
  {$ELSE}
  Result := WindowGone(PtrUInt(Wnd));
  {$ENDIF}
end;

procedure TfrmMain.TypeChosen(Entry: TVaultEntry);
var
  ID: string;
  Tries: integer;
begin
  if (Entry = nil) or (WindowMgr = nil) or (FFoundWindow = 0) or (GetTickCount64 < FTypedAt + 1500) then
    Exit;
  FTypedAt := GetTickCount64;
  ID := Entry.ID;
  frmAutoInput.Clear(nil);
  WindowMgr.ActivateWindow(FFoundWindow);
  Tries := 0;
  while (WindowNow <> FFoundWindow) and (Tries < 20) do
  begin
    Sleep(50);
    Application.ProcessMessages;
    Inc(Tries);
  end;
  Entry := FVault.Find(ID);
  if FLocked or (Entry = nil) then
    Exit;
  if WindowNow <> FFoundWindow then
  begin
    FToast.Show('The window the login was looked up for is not in front, so nothing was typed.');
    Exit;
  end;
  // the window puts the caret back in its box first
  Sleep(400);
  Inc(FDialogs);  // keeps the entry until the typing is done
  try
    FTyper.TypeText(Entry[efPassword], FFoundWindow);
  finally
    Dec(FDialogs);
  end;
  RememberProgram(Entry);
end;

// Another window came in front: one a login was typed into with the assistant
// before gets the list of those logins, without the hotkey. Only the window in
// front is looked at, and only when it changed; nothing of it is kept.
procedure TfrmMain.WatchWindows(Sender: TObject);
var
  Wnd: TWindowHandle;
  Info: TWindowInfo;
  Mark: string;
  Rows: TPopupRows;
  Row: TPopupRow;
  Entry: TVaultEntry;
begin
  // the assistant goes with the window it was opened for
  if (frmAutoInput <> nil) and frmAutoInput.Visible and (FFoundWindow <> 0) and WindowClosed(FFoundWindow) then
    frmAutoInput.Clear(nil);
  GoBackToBox;
  if (WindowMgr = nil) or (FWatch = nil) then
    Exit;
  Wnd := WindowNow;
  // Agneta's own windows come and go in between; back from them is no change
  if (Wnd <> 0) and (WindowMgr.GetWindowPID(Wnd) = GetProcessID) then
    Exit;
  Mark := '';
  if Wnd <> 0 then
    Mark := WindowMgr.GetWindowTitle(Wnd);
  if (Wnd = FLastWindow) and (Mark = FLastTitle) then
    Exit;
  FLastWindow := Wnd;
  FLastTitle := Mark;
  if (Wnd = 0) or (Wnd = FNotHere) or FPopup.Visible or DialogOpen or ((frmAutoInput <> nil) and frmAutoInput.Visible) then
    Exit;
  if not WindowMgr.GetWindowInfo(Wnd, Info) or (Info.ProcessID = GetProcessID) then
    Exit;
  // a box the accessibility service told of has a list of its own
  if (FWatch.Current.Kind <> lfNone) and (longword(FWatch.Current.ProcessID) = Info.ProcessID) then
    Exit;
  Mark := WindowMark(ProgramKey(Info.ProcessName, Info.ClassName), Info.Title);
  if Mark = '' then
    Exit;
  Rows := nil;
  if FLocked then
  begin
    if not FileExists(FVault.FileName) or not FLockedMemory.KnowsWindow(Mark) then
      Exit;
    Rows := WaysToUnlock;
  end
  else
    for Entry in FVault.Entries do
      if (Entry.Deleted = '') and Entry.UsedIn(Mark) then
      begin
        Row := Default(TPopupRow);
        Row.ID := Entry.ID;
        Row.Command := pcNone;
        Row.Title := Entry.Title;
        Row.Detail := Entry[efUsername];
        if Row.Detail = '' then
          Row.Detail := '(no user name)';
        Insert(Row, Rows, Length(Rows));
      end;
  if Rows = nil then
    Exit;
  // what is done most often: the password of the first, then Enter
  if not FLocked then
  begin
    Row := Default(TPopupRow);
    Row.Command := pcTypeEnter;
    Row.Login := Rows[0].ID;
    Row.Title := 'Type the password and press Enter';
    if Length(Rows) > 1 then
      Row.Detail := 'of ' + Rows[0].Title;
    Insert(Row, Rows, 1);
  end;
  // the whole window is what it is for
  FField := Default(TLoginField);
  FField.ProcessID := Info.ProcessID;
  FField.Bounds := Info.Rect;
  FFieldWindow := Wnd;
  FWindowOffer := True;
  FProgram := ProgramKey(Info.ProcessName, Info.ClassName);
  FFoundTitle := Info.Title;
  FPopupAt := GetTickCount64;
  FPopup.ShowRows(BoolToStr(FLocked, 'Agneta is locked', 'Logins used in this window'), Rows, FField.Bounds, Info.ProcessID);
end;

// Where the caret is in that window, as the assistant does it.
procedure TfrmMain.TypeIntoWindow(Entry: TVaultEntry; AndEnter: boolean);
var
  Wnd: TWindowHandle;
begin
  if GetTickCount64 < FTypedAt + 1500 then
    Exit;
  FTypedAt := GetTickCount64;
  Wnd := FFieldWindow;
  if (WindowMgr <> nil) and (WindowNow <> Wnd) then
    WindowMgr.ActivateWindow(Wnd);
  // the window puts the caret back in its box first
  Sleep(400);
  if WindowNow <> Wnd then
    Exit;
  Inc(FDialogs);  // keeps the entry until the typing is done
  try
    FTyper.TypeText(Entry[efPassword], Wnd);
    // only into the same window, after all of it went there
    if AndEnter and (WindowNow = Wnd) then
    begin
      Sleep(100);
      KeyInput.Press(VK_RETURN);
    end;
  finally
    Dec(FDialogs);
  end;
end;

procedure TfrmMain.NavigateTo(Entry: TVaultEntry);
begin
  mnuTrayOpenClick(nil);
  if LeftEntry then
    OpenEntry(Entry, False);
end;

// False when an open entry has changes and is to stay.
function TfrmMain.LeftEntry: boolean;
begin
  Result := True;
  if (Screens.PageIndex <> pgEntry.PageIndex) and not ((Screens.PageIndex = pgGenerate.PageIndex) and FGenerateForEntry) then
    Exit;
  Result := LeaveEntry;
  if Result then
    CloseEntry;
end;

{ Logins offered by themselves }

procedure TfrmMain.ShowTrayState(const State: string);
var
  Picture: TPortableNetworkGraphic;
begin
  mnuTrayLock.Caption := BoolToStr(State = 'LOCKED', 'Unlock...', 'Lock');
  Picture := TPortableNetworkGraphic.Create;
  try
    Picture.LoadFromResourceName(HINSTANCE, 'UI_TRAY_' + State);
    TrayIcon1.Icon.Assign(Picture);
  finally
    Picture.Free;
  end;
end;

// A browser without the option says nothing about its login boxes, and then
// nothing would ever tell why no login is offered.
procedure TfrmMain.CheckBrowser;
var
  AllSet: boolean;
  Found, Which, Restart: string;
begin
  FBrowserCheckAt := GetTickCount64 + 20000;
  Found := BrowserWithoutOption;
  if Found = '' then
  begin
    FBar.Hide('browser');
    FBrowserTold := False;
    Exit;
  end;
  // the message goes soon after the browser is in order
  if FBar.Has('browser') then
    FBrowserCheckAt := GetTickCount64 + 3000;
  if FBrowserTold then
    Exit;
  FBrowserTold := True;
  BrowsersFound(AllSet);
  Which := 'The browser';
  Restart := 'Restart the browser...';
  if IsSteam(Found) then
  begin
    Which := 'Steam';
    Restart := 'Restart Steam...';
  end;
  if AllSet then
    FBar.ShowQuestion(Which + ' was started without the option Agneta needs, so no logins are offered in it.', mtWarning,
      [mrRetry, Restart, mrNo, 'Not now'], 'browser')
  else
    FBar.ShowQuestion(Which + ' is not set up for Agneta yet, so no logins are offered in it.', mtWarning,
      [mrYes, 'Set it up', mrNo, 'Not now'], 'browser');
end;

procedure TfrmMain.AskRestart;
var
  Done, Steam: boolean;
  Question: string;
begin
  Steam := IsSteam(BrowserWithoutOption);
  if Steam then
    Question := 'Restart Steam now? Downloads go on once it is back. End a running game first.'
  else
    Question := 'Restart the browser now? Its tabs open again. Downloads that are running stop, and text ' +
      'typed into a page but not sent is lost. Windows of web apps have to be opened again.';
  if Ask('Browsers', Question, mtConfirmation, [mrYes, 'Restart it', mrCancel, 'Later']) <> mrYes then
    Exit;
  Screen.Cursor := crHourGlass;
  try
    Done := RestartBrowsers;
  finally
    Screen.Cursor := crDefault;
  end;
  FBrowserTold := False;
  FBrowserCheckAt := GetTickCount64 + 20000;
  if not Done and Steam then
    FBar.Show('Steam could not be restarted. End a running game, quit Steam from its menu, and start it again.', mtError, [], 'browser')
  else if not Done then
    FBar.Show('The browser could not be restarted. Close it, and end it in the list of running programs if it stays there.',
      mtError, [], 'browser');
end;

procedure TfrmMain.chkAutoPopupChange(Sender: TObject);
begin
  if not FHotkeysReady then
    Exit;
  if chkAutoPopup.Checked and (FWatch = nil) then
  begin
    FWatch := TLoginWatch.Create(@LoginFieldChanged, @LoginTyped, @LoginSent);
    FWatch.OnMoved := @LoginFieldMoved;
  end
  else if not chkAutoPopup.Checked then
  begin
    FreeAndNil(FWatch);
    tmrSettle.Enabled := False;
    FPopup.Hide;
    FSave.Hide;
    FShelf.Clear;
  end;
end;

procedure TfrmMain.btnBrowsersClick(Sender: TObject);
var
  Found: string;
  AllSet: boolean;
begin
  Found := BrowsersFound(AllSet);
  if Found = '' then
  begin
    FToast.Show('No browser of the Chrome family and no Firefox was found.');
    Exit;
  end;
  try
    if AllSet then
    begin
      if Ask('Browsers', Format('Already set up: %s. Take the option out again?', [Found]), mtConfirmation, [mrYes, 'Take it out', mrCancel]) <> mrYes then
        Exit;
      UndoBrowsers;
      FToast.Show('The browsers are back as they were.');
      Exit;
    end
    else
    begin
      if Ask('Browsers', Format('Found: %s.', [Found]) + LineEnding + LineEnding + 'These programs keep their password boxes to themselves unless they are started with ' +
        'an option. Agneta can add it to your menu entries and desktop shortcuts for them. Any program of yours can ' +
        'then see which page and which box you are in.', mtConfirmation, [mrYes, 'Add it', mrCancel]) <> mrYes then
        Exit;
      SetUpBrowsers;
    end;
    FBrowserTold := False;
    FBrowserCheckAt := GetTickCount64 + 60000;
    if BrowserWithoutOption <> '' then
      AskRestart
    else
      FToast.Show('The browsers are set up.');
  except
    on E: Exception do
      FBar.Show(E.Message, mtError, [], 'browsers');
  end;
end;

// What the list depends on: the same again needs no new one.
function TfrmMain.PopupKey(const Field: TLoginField): string;
begin
  Result := Format('%d|%s|%s|%s|%d|%d|%d', [Ord(Field.Kind), Field.Box.Bus, Field.Box.Path, Field.URL, Ord(Field.SigningUp), Ord(FLocked), Ord(FSave.Visible)]);
end;

function TfrmMain.PopupTooOften: boolean;
begin
  Result := (FPopupTimes[0] > 0) and (GetTickCount64 - FPopupTimes[0] < 3000);
  // until it has been quiet for that long
  if Result then
    FPopupTimes[0] := GetTickCount64;
  if Result and (GetTickCount64 >= FPopupToldAt) then
  begin
    FPopupToldAt := GetTickCount64 + 60000;
    Diag('The list at a login box came up too often, and is held still.');
  end;
end;

// The last stop, whatever makes the list come and go: after a few times on one
// page it stays away until the box is clicked, or nothing asked for a while.
function TfrmMain.OfferStopped(const Field: TLoginField): boolean;
const
  MostShows = 8;
  QuietMs = 20000;
  ClickMs = 1000;
var
  Host: string;
  Shows: integer;
  Tick: QWord;
begin
  Tick := GetTickCount64;
  Host := HostOf(Field.URL);
  if PressedIn(Field.Bounds) then
    FPressedAt := Tick;
  // All boxes of a site count together, as a page may go back and forth, and
  // a second site does not start the count of the first again. A
  // person who clicks from box to box may do so for as long as they like.
  if (Tick - FOfferTriedAt > QuietMs) or ((Tick - FPressedAt < ClickMs) and Field.Bounds.Contains(Mouse.CursorPos)) then
    FOffers.Clear;
  FOfferTriedAt := Tick;
  Shows := StrToIntDef(FOffers.Values['@' + Host], 0);
  Result := Shows >= MostShows;
  if Shows = MostShows then
  begin
    Diag('The list at a login box kept coming and going, and stays away until the box is clicked.');
    FOffers.Values['@' + Host] := IntToStr(Shows + 1);
  end;
end;

procedure TfrmMain.PopupShown(const Field: TLoginField);
var
  I: integer;
  Host: string;
begin
  Host := '@' + HostOf(Field.URL);
  FOffers.Values[Host] := IntToStr(StrToIntDef(FOffers.Values[Host], 0) + 1);
  FPopupAt := GetTickCount64;
  FPopupKey := PopupKey(Field);
  for I := 0 to High(FPopupTimes) - 1 do
    FPopupTimes[I] := FPopupTimes[I + 1];
  FPopupTimes[High(FPopupTimes)] := FPopupAt;
end;

// Some pages take the focus from a box and give it back over and over. The
// list stays where it is meanwhile, or nobody could click it.
procedure TfrmMain.LoginFieldChanged(const Field: TLoginField);
begin
  if not FBoxAsked then
    FBoxLetGo := False;
  tmrSettle.Enabled := False;
  if FPopup.Visible and not FWindowOffer and (WindowNow = FFieldWindow) then
  begin
    if (Field.Kind <> lfNone) and (PopupKey(Field) = FPopupKey) then
    begin
      FField := Field;
      FPopup.Follow(Field.Bounds);
      Exit;
    end;
    if (Field.Kind = lfNone) or PopupTooOften then
    begin
      tmrSettle.Enabled := True;
      Exit;
    end;
  end
  else if (Field.Kind <> lfNone) and (FFollowID = '') and PopupTooOften then
  begin
    tmrSettle.Enabled := True;
    Exit;
  end;
  OfferAt(Field);
end;

// Nothing changed for a moment, so now it counts.
procedure TfrmMain.tmrSettleTimer(Sender: TObject);
begin
  tmrSettle.Enabled := False;
  if FWatch <> nil then
    OfferAt(FWatch.Current);
end;

// True when the page has a password box after this one.
function HasPasswordBox(const Field: TLoginField): boolean;
var
  Login: TLoginForm;
begin
  Login := TLoginForm.Create(Field);
  try
    Result := Login.Password.Path <> '';
  finally
    Login.Free;
  end;
end;

procedure TfrmMain.OfferAt(const Field: TLoginField);
var
  Rows: TPopupRows;
  Row: TPopupRow;
  Entry: TVaultEntry;
  Host, Heading, Follow: string;
  Logins: integer;

  procedure AddCommand(const Title: string; Command: TPopupCommand);
  begin
    Row := Default(TPopupRow);
    Row.Title := Title;
    Row.Command := Command;
    case Command of
      pcNewPassword: Row.Detail := 'Choose one, and Agneta types it in';
      pcUnsaved: Row.Detail := Trim(FSave.Login.UserName + '  -  made for ' + HostOf(FSave.Login.URL));
    end;
    Insert(Row, Rows, Length(Rows));
  end;

begin
  // a box left somewhere is no reason to take the list of a window away
  if FWindowOffer and FPopup.Visible and (Field.Kind = lfNone) then
    Exit;
  FPopup.Hide;
  FWindowOffer := False;
  tmrClick.Enabled := Field.Kind <> lfNone;
  if FLocked then
    ShowTrayState('LOCKED')
  else
    ShowTrayState('UNLOCKED');
  if (Field.Kind = lfNone) or DialogOpen or ((frmAutoInput <> nil) and frmAutoInput.Visible) then
    Exit;
  Host := HostOf(Field.URL);

  // a box for a code comes right after, and nothing was typed into it yet
  if not FLocked and (Field.Kind <> lfCode) and ((GetTickCount64 < FFilledUntil) or ((GetTickCount64 < FFilledUntil + 4000) and
    ((Field.Box.Path = FFilledUser) or (Field.Box.Path = FFilledPassword)))) then
    Exit;

  // the second half of a login whose user name was just typed
  Follow := FFollowID;
  FFollowID := '';
  if (Follow <> '') and not FLocked and (Field.Kind = lfPassword) and (Host = FFollowHost) and (GetTickCount64 < FFollowUntil) then
  begin
    Entry := FVault.Find(Follow);
    if (Follow = UnsavedID) and FSave.Visible and StillInField(Field) then
      FTyper.FillField(Field, FFieldWindow, FSave.Password)
    else if (Entry <> nil) and StillInField(Field) and not LostEncryption(Field.URL, Entry[efURL]) and not OtherPort(Field.URL, Entry[efURL]) then
      FTyper.FillField(Field, FFieldWindow, Entry[efPassword]);
    Exit;
  end;

  if (Host <> '') and (FQuietSites.IndexOf(Host) >= 0) then
    Exit;
  // a site nobody wants a login saved for has none to see either
  if FLocked and FLockedMemory.IsQuiet(Host) then
    Exit;
  // a password for it is just being chosen
  if FSave.Visible and FSave.Making and FSave.IsHere(Field.URL) then
    Exit;
  if OfferStopped(Field) then
    Exit;
  FField := Field;
  FFieldWindow := WindowNow;

  Rows := nil;
  Logins := 0;
  if Field.Kind = lfCode then
  begin
    if not FLocked then
      Rows := CodeRows(Field);
    if (Rows = nil) and not FLocked then
      Rows := PageCode(Field);
    if Rows = nil then
      Exit;
    PopupShown(Field);
    FPopup.ShowRows('One-time code for ' + Host, Rows, Field.Bounds, Field.ProcessID);
    Exit;
  end;
  if FLocked then
  begin
    // A box for a name alone is no reason to ask for the master password,
    // except on a page for signing in, where the password may come next.
    if not FileExists(FVault.FileName) or ((Field.Kind <> lfPassword) and not HasPasswordBox(Field) and not ((Field.Kind = lfUserName) and SignInPage(Field.URL))) then
      Exit;
    Rows := WaysToUnlock;
  end
  else
  begin
    Rows := LoginsFor(FVault, Field, ProgramKey(ActiveWindow.ProcessName, ActiveWindow.ClassName));
    if (Rows <> nil) and not FBoxAsked and MayBeRecipient(FVault, Field) and not HasPasswordBox(Field) then
      Rows := nil;
    Logins := Length(Rows);
    if (Logins = 0) and not FSave.Visible and IsQuiet(FVault, Host) then
      Exit;
    // the one just made, for the second box, a form that came back empty, or
    // to try it where one signs in, which may be at another address
    if FSave.Visible and (FSave.Password <> '') and Field.OnWebPage and (FSave.IsHere(Field.URL) or (Rows = nil)) and not LostEncryption(Field.URL, FSave.Login.URL) then
    begin
      AddCommand('The new login, not saved yet', pcUnsaved);
      Delete(Rows, High(Rows), 1);
      Insert(Row, Rows, 0);
    end
    else if MadeHere(FVault, Host) >= 0 then
      AddCommand('Save the login with the password made here...', pcSaveMade);
    if (Rows = nil) and (Field.Kind = lfUserName) and not SignInPage(Field.URL) then
      Exit;
    if (Field.Kind = lfPassword) and (Host <> '') then
      if Field.SigningUp and not FSave.Visible then
      begin
        // what one came for goes first
        AddCommand('Sign up with a new password', pcNewPassword);
        Delete(Rows, High(Rows), 1);
        Insert(Row, Rows, 0);
      end
      else
        AddCommand('Make a new password', pcNewPassword);
    AddCommand('Another login...', pcOther);
  end;
  Heading := Host;
  if Heading = '' then
    Heading := 'this window';
  if FLocked then
    Heading := 'Agneta is locked'
  else if Logins = 0 then
  begin
    Heading := 'No login saved for ' + Heading;
    for Entry in FVault.Entries do
      if (Entry.Deleted = '') and LostEncryption(Field.URL, Entry[efURL]) and (SiteScore(Host, HostOf(Entry[efURL])) > 0) then
        Heading := 'Not encrypted, so no login is offered';
  end
  else
  begin
    ShowTrayState('FOUND');
    if Pos('http://', LowerCase(Field.URL)) = 1 then
      Heading := 'Not encrypted: ' + Heading;
  end;
  // only a browser has a list of its own
  PopupShown(Field);
  if Field.OnWebPage then
    FPopup.ShowRows(Heading, Rows, Field.Bounds, Field.ProcessID)
  else
    FPopup.ShowRows(Heading, Rows, Field.Bounds, 0);
end;

// Nothing may be typed once the focus is anywhere else.
function TfrmMain.StillInField(const Field: TLoginField): boolean;
begin
  Result := (FWatch <> nil) and (FWatch.Current.Serial = Field.Serial) and (FWatch.Current.Kind = Field.Kind) and (WindowNow = FFieldWindow);
end;

function TfrmMain.TypingAllowed: boolean;
begin
  Result := not FLockDue;
end;

procedure TfrmMain.TypingStarts(Sender: TObject);
begin
  FLastActivity := GetTickCount64;
end;

procedure TfrmMain.TypingStopped(const Why: string);
begin
  FToast.Show(Why);
end;

// The digits of an authenticator for this page.
function TfrmMain.CodeRows(const Field: TLoginField): TPopupRows;
var
  Setup: TCodeSetup;
  Row: TPopupRow;
begin
  Result := CodesFor(FVault, Field.URL);
  if FSave.Visible and FSave.IsHere(Field.URL) and not LostEncryption(Field.URL, FSave.Login.URL) and ReadCodeSetup(FSave.CodeSetup, Setup) then
  begin
    Row := Default(TPopupRow);
    Row.Command := pcUnsavedCode;
    Row.Title := 'The code of the new login';
    Row.Detail := CodeNow(Setup);
    Insert(Row, Result, 0);
  end;
end;

// A page that sets up an authenticator has a QR code and a box for the digits.
// Only looked for when there is a login it could belong to.
function TfrmMain.PageCode(const Field: TLoginField): TPopupRows;
var
  Row: TPopupRow;
  Found: TCodeLabels;
  Skipped, I: integer;
begin
  Result := nil;
  if FSave.Visible and FSave.IsHere(Field.URL) then
  begin
    Row := Default(TPopupRow);
    Row.Command := pcKeepCode;
    Row.Title := 'Keep this one-time code';
    Row.Detail := 'with the new login, and type the digits';
    Insert(Row, Result, 0);
  end
  else
    Result := WithoutCode(FVault, Field.URL);
  if (Result = nil) or (WindowMgr = nil) then
    Exit(nil);
  Found := ReadCodeList(string.Join(LineEnding, CodesOnScreen(WindowMgr.GetWindowRect(WindowNow))), Skipped);
  if Length(Found) <> 1 then
    Exit(nil);
  FPageCode := Found[0].Setup;
  // the one it was made for, when the code says so
  for I := High(Result) downto 0 do
    if (Length(Result) > 1) and (Found[0].Account <> '') and not SameText(FVault.Find(Result[I].ID)[efUsername], Found[0].Account) then
      Delete(Result, I, 1);
end;

procedure TfrmMain.TypeCode(const CodeSetup: string);
var
  Setup: TCodeSetup;
begin
  if ReadCodeSetup(CodeSetup, Setup) then
    FTyper.FillField(FField, FFieldWindow, CodeNow(Setup));
end;

// Entry is nil for the login that is not saved yet.
procedure TfrmMain.KeepCode(Entry: TVaultEntry);
begin
  if Entry = nil then
    FSave.CodeSetup := FPageCode
  else
  begin
    // it may be open with changes of its own
    if (Entry = FEntry) and not LeftEntry then
      Exit;
    Entry.Change(efTOTP, FPageCode);
    if not SaveVault then
      Exit;
    FToast.Show('The one-time code is kept with ' + Entry.Title + '.');
  end;
  if StillInField(FField) then
    TypeCode(FPageCode);
end;

procedure TfrmMain.PopupChosen(const Row: TPopupRow);
var
  I: integer;
  Entry: TVaultEntry;
begin
  // a click that was meant for what is below
  if GetTickCount64 < FPopupAt + 300 then
    Exit;
  FBackTo := 0;
  {$IFDEF DARWIN}
  // The click brought Agneta in front; what goes into the box needs the
  // browser back first.
  if not FLocked and (((Row.ID <> '') and (Row.Command <> pcAlike)) or (Row.Command in [pcKeepCode, pcUnsavedCode, pcUnsaved, pcTypeEnter])) then
    BringBack(FField.ProcessID);
  {$ENDIF}
  if Row.Command = pcTypeEnter then
  begin
    Entry := nil;
    if FWindowOffer and not FLocked then
      Entry := FVault.Find(Row.Login);
    if Entry <> nil then
      TypeIntoWindow(Entry, True);
    Exit;
  end;
  if Row.ID = '' then
  begin
    if Row.Command = pcNewPassword then
      MakeNew
    else if Row.Command = pcUnsaved then
      UseUnsaved
    else if Row.Command in [pcKeepCode, pcUnsavedCode] then
    begin
      if FLocked or not FSave.Visible or not StillInField(FField) then
        Exit;
      if Row.Command = pcKeepCode then
        KeepCode(nil)
      else
        TypeCode(FSave.CodeSetup);
    end
    else if Row.Command = pcSaveMade then
    begin
      if FLocked then
        Exit;
      I := MadeHere(FVault, HostOf(FField.URL));
      mnuTrayOpenClick(nil);
      if (I < 0) or not LeftEntry then
        Exit;
      mnuGeneratorClick(nil);
      AskMade(I, True);
    end
    else if FLocked then
      UnlockFrom(Row.Command)
    else
      FindLogin;
    Exit;
  end;
  if FWindowOffer then
  begin
    Entry := nil;
    if not FLocked then
      Entry := FVault.Find(Row.ID);
    if Entry <> nil then
      TypeIntoWindow(Entry, False);
    Exit;
  end;
  if FLocked or not StillInField(FField) then
    Exit;
  Entry := FVault.Find(Row.ID);
  if Entry = nil then
    Exit;
  if Row.Command = pcAlike then
  begin
    UseAlike(Entry);
    Exit;
  end;
  if Row.Command in [pcCode, pcKeepCode] then
  begin
    if Row.Command = pcCode then
      TypeCode(Entry[efTOTP])
    else
      KeepCode(Entry);
    Exit;
  end;
  if FField.OnWebPage then
    FillLogin(Entry)
  else
    FTyper.FillField(FField, FFieldWindow, Entry[efPassword]);
end;

// The login in the save window: into a form to sign up with, or one to sign in.
procedure TfrmMain.UseUnsaved;
var
  Form: TLoginForm;
  Choosing: boolean;
begin
  if FLocked or not FSave.Visible or not StillInField(FField) then
    Exit;
  Form := TLoginForm.Create(FField);
  Choosing := FField.SigningUp or (Form.Again.Path <> '') or (FWatch.Typed.NewPassword and FSave.IsHere(FField.URL) and (Form.User.Path = '') and (FField.Kind = lfPassword));
  Form.Free;
  if Choosing then
  begin
    FillNew(FSave.Password);
    Exit;
  end;
  if not FSave.IsHere(FField.URL) then
    FSave.OtherSite := FField.URL;
  FTriedNew := True;
  FillSignIn(FSave.Login.UserName, FSave.Password, UnsavedID);
end;

function TfrmMain.BrowserPlace: TRect;
begin
  Result := Rect(0, 0, 0, 0);
  if (WindowMgr <> nil) and (FSaveWindow <> 0) then
    Result := WindowMgr.GetWindowRect(FSaveWindow);
end;

// The same name under another ending: the owner's or a fake's.
procedure TfrmMain.UseAlike(Entry: TVaultEntry);
var
  Host, ID: string;
begin
  Host := HostOf(FField.URL);
  ID := Entry.ID;
  if Ask('Another site', Format('This page is %s, and the login is for %s.', [Host, HostOf(Entry[efURL])]) + LineEnding + LineEnding +
    'Many companies have both. Fake sites use such names too. Offer the login here from now on?', mtWarning, [mrYes, 'Offer it here', mrCancel, 'Cancel']) = mrYes then
  begin
    Entry := FVault.Find(ID);
    if (Entry <> nil) and OfferAtSite(Entry, Host) then
      SaveVault;
  end;
  // back to the box, which brings the list up again
  if (WindowMgr <> nil) and (FFieldWindow <> 0) then
    WindowMgr.ActivateWindow(FFieldWindow);
end;

// Fills both boxes, whichever one the list was shown for.
procedure TfrmMain.FillLogin(Entry: TVaultEntry);
begin
  FillSignIn(Entry[efUsername], Entry[efPassword], Entry.ID);
end;

procedure TfrmMain.FillSignIn(const UserName, APassword, ID: string);
const
  // enough to press Next and have the page for the password come up
  NextPage = 60000;
var
  Login: TLoginForm;
  Arrived: integer;
begin
  Screen.Cursor := crHourGlass;
  // typing handles messages, so the news of it comes in meanwhile
  FFilledUntil := GetTickCount64 + 20000;
  Inc(FDialogs);  // nothing locks or reloads until it is done
  Login := TLoginForm.Create(FField);
  try
    if Login.User.Path <> '' then
      FTyper.FillBox(FField, FFieldWindow, Login, Login.User, UserName, Arrived);
    if (Login.Password.Path = '') or not FTyper.FillBox(FField, FFieldWindow, Login, Login.Password, APassword, Arrived) then
    begin
      FFollowID := ID;
      FFollowHost := HostOf(FField.URL);
      FFollowUntil := GetTickCount64 + NextPage;
    end;
  finally
    FFilledUser := Login.User.Path;
    FFilledPassword := Login.Password.Path;
    Login.Free;
    Dec(FDialogs);
    Screen.Cursor := crDefault;
    FFilledUntil := GetTickCount64 + 700;
  end;
end;

// Opens the window to choose a password nobody had to think of.
procedure TfrmMain.MakeNew;
var
  Filled: TTypedLogin;
begin
  if FLocked or not StillInField(FField) then
    Exit;
  if FSave.Visible and FSave.IsHere(FField.URL) then
  begin
    // it may have come up for another window of the site
    FSaveWindow := FFieldWindow;
    FSave.Another;
    Exit;
  end;
  Filled := FWatch.Typed;
  if SiteScore(HostOf(Filled.URL), HostOf(FField.URL)) = 0 then
    Filled.UserName := '';
  Filled.URL := FField.URL;
  Filled.Bounds := FField.Bounds;
  OfferSave(Filled, '');
  FSave.SetMaker(seChars.Value, chkPWGsymbols.Checked);
  FSave.Another;
end;

// The same settings as on the page of the generator.
function TfrmMain.MakeAnother(Length: integer; Symbols: boolean): string;
begin
  FLastActivity := GetTickCount64;
  if Length > 0 then
    seChars.Value := Length;
  chkPWGsymbols.Checked := Symbols;
  Result := MakePassword;
end;

// Back to the browser, and into the boxes for it.
function TfrmMain.UseMade(const APassword: string): boolean;
const
  Patience = 1500;
var
  Start: QWord;
  Field: TLoginField;
begin
  Result := False;
  if FLocked or DialogOpen or (FWatch = nil) or (WindowMgr = nil) then
    Exit;
  FFilledUntil := GetTickCount64 + 20000;
  Inc(FDialogs);
  try
    if WindowNow <> FSaveWindow then
      WindowMgr.ActivateWindow(FSaveWindow);
    Start := GetTickCount64;
    repeat
      Application.ProcessMessages;
      Sleep(20);
      Field := FWatch.Current;
    until ((WindowNow = FSaveWindow) and (Field.Kind <> lfNone)) or (GetTickCount64 - Start > Patience);
  finally
    Dec(FDialogs);
    FFilledUntil := GetTickCount64 + 700;
  end;
  // the box may have lost the focus, then it is the one it was made for
  if (Field.Kind <> lfNone) and FSave.IsHere(Field.URL) then
    FField := Field;
  if FLockDue or (WindowNow <> FSaveWindow) or not FSave.IsHere(FField.URL) then
  begin
    FToast.Show('Click into the password box of the page, then try again.');
    Exit;
  end;
  FFieldWindow := FSaveWindow;
  if KeepMade(APassword, FField) then
    Result := FillNew(APassword)
  else
    FToast.Show('The new password could not be saved, so it was not used.');
end;

// Into both boxes of a form to sign up with or to change a password.
function TfrmMain.FillNew(const New: string): boolean;
var
  Login: TLoginForm;
  Arrived: integer;
begin
  Screen.Cursor := crHourGlass;
  FFilledUntil := GetTickCount64 + 20000;
  Inc(FDialogs);
  Login := TLoginForm.Create(FField);
  try
    Result := FTyper.FillBox(FField, FFieldWindow, Login, Login.New, New, Arrived);
    if not Result then
      FToast.Show('The password box was not found, so nothing was typed.')
    else if (Arrived >= 0) and (Arrived <> UTF8Length(New)) then
    begin
      Result := False;
      FToast.Show(Format('The site''s box took only %d of %d characters. Make a password of %d characters or fewer.', [Arrived, UTF8Length(New), Arrived]));
    end
    else if Login.Again.Path <> '' then
      FTyper.FillBox(FField, FFieldWindow, Login, Login.Again, New, Arrived);
  finally
    FFilledUser := Login.New.Path;
    FFilledPassword := Login.Again.Path;
    Login.Free;
    Dec(FDialogs);
    Screen.Cursor := crDefault;
    FFilledUntil := GetTickCount64 + 700;
  end;
end;

procedure TfrmMain.LoginFieldMoved(const Field: TLoginField);
begin
  if not FPopup.Visible or (Field.Serial <> FField.Serial) then
    Exit;
  FField.Bounds := Field.Bounds;
  FPopup.Follow(Field.Bounds);
end;

// The browser says nothing when the box that has the focus is clicked again.
procedure TfrmMain.tmrClickTimer(Sender: TObject);
const
  Anywhere: TRect = (Left: -100000; Top: -100000; Right: 100000; Bottom: 100000);
var
  Field: TLoginField;
  Pressed: boolean;
begin
  // asked once, as on Windows a short tap is told only once
  Pressed := PressedIn(Anywhere);
  if Pressed then
    FPressedAt := GetTickCount64;
  if FWatch <> nil then
    Field := FWatch.Current;
  if (FWatch = nil) or (Field.Kind = lfNone) then
    tmrClick.Enabled := False
  else if not Pressed or not Field.Bounds.Contains(Mouse.CursorPos) then
    FBoxLetGo := True
  else if not FPopup.Visible then
  begin
    FBoxAsked := FBoxLetGo;
    if FBoxLetGo then
      FOffers.Clear;
    FBoxLetGo := False;
    // asked for by a person, it does not wait for the page to settle
    tmrSettle.Enabled := tmrSettle.Enabled and not FBoxAsked;
    if FBoxAsked then
      OfferAt(Field)
    else
      LoginFieldChanged(Field);
    FBoxAsked := False;
  end;
end;

function TfrmMain.PopupPicture(const Row: TPopupRow): TGraphic;
var
  Entry: TVaultEntry;
begin
  Result := nil;
  if not FLocked then
    Entry := FVault.Find(Row.ID);
  if not FLocked and (Entry <> nil) then
    Result := PictureOf(Entry);
end;

// The window to save a login follows what is typed into the page.
procedure TfrmMain.LoginTyped(const Login: TTypedLogin);
begin
  if FSave.Visible then
    FSave.Follow(Login)
  // a password of one's own in a form to sign up with
  else if Login.NewPassword and (Login.Length > 0) and not FLocked and MaySave(Login.URL, chkPlainPages.Checked) and (FQuietSites.IndexOf(HostOf(Login.URL)) < 0) and
    not IsQuiet(FVault, HostOf(Login.URL)) and not DialogOpen and (KnownLogin(FVault, Login) = nil) then
    OfferSave(Login, '');
end;

// A login form was sent. Asks when it was one the vault does not have.
procedure TfrmMain.LoginSent(const Login: TTypedLogin);
begin
  if FLocked then
    HoldSent(Login)
  else if FSave.Visible and FSave.IsFor(Login) then
  begin
    FSave.Follow(Login);
    FSave.Sent(FTriedNew, False);
  end
  // a window that is open for another site stays; this one waits for it
  else if FSave.Visible then
    FShelf.Put(Login, GetTickCount64)
  else
    OfferSeen(Login);
end;

// Signed in while the vault was locked, and only the vault knows whether the
// login is new. It waits in memory for the unlock, and a notice says so.
procedure TfrmMain.HoldSent(const Login: TTypedLogin);
var
  Host: string;
begin
  Host := HostOf(Login.URL);
  if not MaySave(Login.URL, chkPlainPages.Checked) or not FileExists(FVault.FileName) or FLockedMemory.IsQuiet(Host) then
    Exit;
  FShelf.Put(Login, GetTickCount64);
  if FLockedMemory.Knows(Login) or (FQuietSites.IndexOf(Host) >= 0) or DialogOpen then
    Exit;
  FField := Default(TLoginField);
  FField.URL := Login.URL;
  // where the box was, without a frame around a box that is gone
  FField.Bounds := Bounds(Login.Bounds.Left, Login.Bounds.Top, 0, 0);
  FFieldWindow := WindowNow;
  FPopupAt := GetTickCount64;
  FPopup.ShowRows('Unlock to save the login for ' + Host, WaysToUnlock, FField.Bounds, 0);
end;

// Asks about a login that was signed in with, when the vault does not have it
// or has it with another password. False when there was nothing to ask.
function TfrmMain.OfferSeen(const Login: TTypedLogin): boolean;
var
  Made: string;
  State: TSeenState;
  I: integer;
begin
  Result := False;
  if not MaySave(Login.URL, chkPlainPages.Checked) or IsQuiet(FVault, HostOf(Login.URL)) then
    Exit;
  Made := '';
  I := MadeHere(FVault, HostOf(Login.URL));
  if (I >= 0) and (UTF8Length(FVault.Made[I].Password) = Login.Length) then
    Made := FVault.Made[I].Password;
  State := StateOf(FVault, Login);
  if ((State = ssSaved) and (Made = '')) or not FAsked.MayAsk(Login, GetTickCount64) then
    Exit;
  OfferSave(Login, Made);
  FSave.Sent(False, State = ssChanged);
  Result := True;
end;

// After the unlock: the newest login that is worth asking about. The others
// follow when its window is closed.
procedure TfrmMain.OfferHeld;
var
  Login: TTypedLogin;
  Asked: boolean;
begin
  repeat
    if not FShelf.Take(GetTickCount64, Login) then
      Exit;
    Asked := OfferSeen(Login);
    WipeLogin(Login);
  until Asked;
end;

procedure TfrmMain.OfferSave(const Login: TTypedLogin; const APassword: string);
var
  Window: TWindowHandle;
  Place: TRect;
begin
  Window := WindowNow;
  FSaveWindow := Window;
  FTriedNew := False;
  Place := Login.Bounds;
  if WindowMgr <> nil then
    Place := WindowMgr.GetWindowRect(Window);
  FSave.Offer(Login, APassword, Place);
  // the page goes on being typed in
  if (WindowMgr <> nil) and (Window <> 0) then
    WindowMgr.ActivateWindow(Window);
  FFilledUntil := GetTickCount64 + 1000;
end;

// A new login, or a new password for the one there is.
function TfrmMain.SaveTyped(const Login: TTypedLogin; const APassword: string): boolean;
var
  Entry, Before: TVaultEntry;
  WasUnsaved: boolean;
  Page: string;
begin
  Result := False;
  if FLocked or DialogOpen then
    Exit;
  FLastActivity := GetTickCount64;
  Entry := LoginOf(FVault, Login.URL, Login.UserName);
  // it may be open with changes of its own
  if (Entry <> nil) and (Entry = FEntry) and not LeftEntry then
    Exit;
  WasUnsaved := FUnsaved;
  Before := nil;
  if Entry <> nil then
  begin
    Before := TVaultEntry.Create;
    Before.CopyFrom(Entry);
    Entry.Change(efPassword, APassword);
    if FSave.OwnTitle then
      Entry.Change(efName, FSave.SavedTitle);
    if FSave.OwnURL then
      Entry.Change(efURL, FSave.SavedURL);
  end
  else
  begin
    Entry := TVaultEntry.Create;
    Entry.Fill(efName, FSave.SavedTitle);
    Entry.Fill(efURL, FSave.SavedURL);
    Entry.Fill(efUsername, Login.UserName);
    Entry.Fill(efPassword, APassword);
    Entry.PasswordSet := Entry.Created;
    FVault.Add(Entry);
  end;
  if FSave.CodeSetup <> '' then
    Entry.Change(efTOTP, FSave.CodeSetup);
  // saved after all, so the site is asked about again
  for Page in FVault.QuietSites do
    if SiteScore(HostOf(Login.URL), Page) > 0 then
      FVault.SetQuietSite(Page, False);
  // it was used on these pages too, whatever address it is kept with
  for Page in [Login.URL, FSave.OtherSite] do
    if (HostOf(Page) <> '') and not BelongsTo(Entry, Page) then
      OfferAtSite(Entry, HostOf(Page));
  Result := SaveVault;
  if Result then
  begin
    GetIcons;
    FToast.Show('Saved ' + Entry.Title + '.');
  end
  else
  begin
    if Before <> nil then
      Entry.CopyFrom(Before)
    else
      FVault.Entries.Remove(Entry);
    FUnsaved := WasUnsaved;
  end;
  Before.Free;
  RefreshList;
end;

procedure TfrmMain.PopupOpen(const Row: TPopupRow);
var
  Entry: TVaultEntry;
begin
  Entry := nil;
  if not FLocked then
    Entry := FVault.Find(Row.ID);
  if Entry <> nil then
    NavigateTo(Entry);
end;

function TfrmMain.PopupPassword(const Row: TPopupRow): string;
var
  Entry: TVaultEntry;
  Setup: TCodeSetup;
begin
  Result := '';
  if FLocked then
    Exit;
  Entry := FVault.Find(Row.ID);
  if Entry <> nil then
    Result := Entry[efPassword];
  if (Row.Command = pcCode) and (Entry <> nil) and ReadCodeSetup(Entry[efTOTP], Setup) then
    Result := CodeNow(Setup);
end;

// Escape closes that list, and the page gets to know nothing of it.
procedure TfrmMain.PopupBrowserList(Sender: TObject);
begin
  if StillInField(FField) then
    KeyInput.Press(VK_ESCAPE);
end;

procedure TfrmMain.PopupDismissed(Sender: TObject);
var
  Host: string;
  WasUnsaved: boolean;
begin
  FBackTo := 0;
  if (Sender = FPopup) and FWindowOffer then
  begin
    FNotHere := FFieldWindow;
    FWindowOffer := False;
  end;
  if Sender = FSave then
  begin
    // not for this site: kept in the vault, as that is where sites are secret
    Host := HostOf(FSave.Login.URL);
    WasUnsaved := FUnsaved;
    if not FLocked and FVault.SetQuietSite(Host, True) and not SaveVault then
      FUnsaved := WasUnsaved;
    Exit;
  end;
  Host := HostOf(FField.URL);
  if Host <> '' then
    FQuietSites.Add(Host);
  // the notice about a login to save has no box
  if FLocked and (FField.Kind = lfNone) then
    FShelf.Drop(Host);
end;

// The sites that "Never for this site" was chosen for.
procedure TfrmMain.btnQuietSitesClick(Sender: TObject);
var
  Sites: TStringArray;
  Site: string;
  WasUnsaved: boolean;
begin
  if FLocked then
    Exit;
  Sites := FVault.QuietSites;
  if Sites = nil then
  begin
    Ask('Sites Agneta skips', 'Agneta skips no site. "Never for this site", in the window that offers to save a login, puts a site here.', mtInformation, [mrOk]);
    Exit;
  end;
  if Ask('Sites Agneta skips', 'Agneta offers no logins at these sites and does not ask to save one:' + LineEnding + LineEnding +
    string.Join(LineEnding, Sites), mtInformation, [mrCancel, 'Close', mrYes, 'Ask about all of them again']) <> mrYes then
    Exit;
  for Site in Sites do
    FVault.SetQuietSite(Site, False);
  WasUnsaved := FUnsaved;
  if SaveVault then
    FToast.Show('No site is skipped anymore.')
  else
    FUnsaved := WasUnsaved;
end;


// ---- security keys ----------------------------------------------------------

procedure TfrmMain.KeyWorkAdd(Line: TFidoLine);
begin
  AddVaultKey(FKeyLock, Line, FKeyPin);
end;

procedure TfrmMain.KeyWorkFind(Line: TFidoLine);
begin
  FKeyIndex := FindVaultKey(FKeyLock, Line, FKeyPin, FKeySecret);
end;

// The one security key that is plugged in. Says so when there is none or more.
function TfrmMain.OpenOneKey(out Line: TFidoLine; out Info: TFidoKeyInfo): boolean;
var
  Names: TStringArray;
begin
  Result := False;
  Line := nil;
  Names := FidoKeysHere;
  if Length(Names) = 0 then
  begin
    Ask('Security key', 'No security key was found. Plug it in and try again.' +
      {$IFDEF LINUX}''{$ELSE}LineEnding + LineEnding + 'On this system Agneta cannot talk to security keys yet.'{$ENDIF},
      mtInformation, [mrOk, 'OK']);
    Exit;
  end;
  if Length(Names) > 1 then
  begin
    Ask('Security key', 'More than one security key is plugged in. Leave only the one you mean.', mtInformation, [mrOk, 'OK']);
    Exit;
  end;
  try
    Line := OpenFidoKey(Names[0]);
    Info := ReadKeyInfo(Line);
    Result := True;
  except
    on E: Exception do
    begin
      FreeAndNil(Line);
      Ask('Security key', 'The security key did not answer: ' + E.Message, mtWarning, [mrOk, 'OK']);
    end;
  end;
end;

function TfrmMain.AskKeyPin(Line: TFidoLine; out Pin: string): boolean;
var
  Tries: integer;
begin
  Tries := -1;
  try
    Tries := PinTriesLeft(Line);
  except
    on Exception do ;
  end;
  Inc(FDialogs);
  try
    Result := AskKeyPinWindow(Tries, Pin) and (Pin <> '') and not FLockDue;
  finally
    Dec(FDialogs);
  end;
end;

procedure TfrmMain.KeyTrouble(const ATitle, AError: string; AStatus: byte);
var
  Words: string;
begin
  if (AError = '') and (AStatus in [0, FidoCanceled]) then
    Exit;
  case AStatus of
    FidoWrongPin: Words := 'That PIN is wrong.';
    $32: Words := 'The key has locked its PIN after too many wrong ones. Only resetting the key opens it again, ' + 'and that erases what it holds.';
    $34: Words := 'Three wrong PINs in a row. Unplug the key, plug it in again and try once more.';
    $27: Words := 'The key was not touched in time.';
    else
      Words := AError;
  end;
  Ask(ATitle, Words, mtWarning, [mrOk, 'OK']);
end;

procedure TfrmMain.btnSecurityKeysClick(Sender: TObject);
var
  Line: TFidoLine;
  Info: TFidoKeyInfo;
  Count: integer;
  Answer: TModalResult;
  Err, Password: string;
  Status: byte;
  HadPhone: boolean;
begin
  Count := SecurityKeyCount(FVault.Lock);
  if Count = 0 then
    Answer := Ask('Security keys', 'A security key such as a YubiKey can open the vault too, instead of the master password. ' +
      'The key stays with you; whoever has the vault file and not the key still needs the password.' + LineEnding + LineEnding +
      'Add two keys and keep the second one safe somewhere else: a key that is lost or reset no longer opens anything. ' +
      'The master password keeps working either way.', mtInformation, [mrYes, 'Add a key', mrRetry, 'Change a key''s PIN', mrCancel, 'Not now'])
  else
    Answer := Ask('Security keys', BoolToStr(Count = 1, 'One security key opens this vault.', Format('%d security keys open this vault.', [Count])) +
      LineEnding + LineEnding + 'To shut a lost key out, the vault gets a new key; then the phone and every security key have to be added again.',
      mtInformation, [mrYes, 'Add a key', mrRetry, 'Change a key''s PIN', mrNo, 'Remove all keys', mrCancel, 'Close']);
  if Answer = mrNo then
  begin
    if not AskCurrentMaster(Password) then
      Exit;
    HadPhone := PhoneReady;
    if not NewVaultKey(Password) then
      Exit;
    WriteLog('All security keys were removed.');
    FToast.Show('No security key opens the vault anymore.' + BoolToStr(HadPhone, ' Connect the phone again.', ''));
    Exit;
  end;
  if Answer = mrRetry then
  begin
    ChangeKeyPinAsked;
    Exit;
  end;
  if Answer <> mrYes then
    Exit;
  if not OpenOneKey(Line, Info) then
    Exit;
  try
    if not Info.KeepsSecrets then
    begin
      Ask('Security keys', 'This key cannot make the secret a vault needs (FIDO2 hmac-secret). A YubiKey 5 can.', mtWarning, [mrOk, 'OK']);
      Exit;
    end;
    FKeyPin := '';
    if Info.HasPin then
    begin
      if not AskKeyPin(Line, FKeyPin) then
        Exit;
    end
    else if Ask('Security keys', 'This key has no PIN, so whoever holds it and a copy of the vault file gets in. ' + 'Setting a PIN on the key first is safer.',
      mtWarning, [mrYes, 'Add it anyway', mrCancel, 'Cancel']) <> mrYes then
      Exit;
    FKeyLock := FVault.Lock;
    if not RunWithTouch('Add a security key', Line, @KeyWorkAdd, Err, Status) then
    begin
      KeyTrouble('Security keys', Err, Status);
      Exit;
    end;
    if not SaveLock(FKeyLock) then
      Exit;
    WriteLog('A security key was added.');
    if SecurityKeyCount(FVault.Lock) = 1 then
      Ask('Security keys', 'The key opens the vault now. Add a second one as a spare, and keep it somewhere else.', mtInformation, [mrOk, 'OK'])
    else
      FToast.Show('The key opens the vault now.');
  finally
    FKeyPin := '';
    FKeyLock := Default(TVaultLock);
    Line.Free;
  end;
end;

// Brought up to be unlocked, with the key already in: its PIN is asked at once,
// one time per lock. Escape leaves the password box, and costs no try of the
// PIN.
procedure TfrmMain.FormActivate(Sender: TObject);
begin
  if FLocked and not FKeyAsked and chkKeyAtOnce.Checked and btnKeyUnlock.Visible and not DialogOpen and (Screens.PageIndex = pgLock.PageIndex) then
    Application.QueueAsyncCall(@KeyAtOnce, 0);
end;

procedure TfrmMain.KeyAtOnce(Data: PtrInt);
begin
  if not FLocked or FKeyAsked or DialogOpen or not Active then
    Exit;
  if Length(FidoKeysHere) <> 1 then
    Exit;
  FKeyAsked := True;
  btnKeyUnlockClick(nil);
end;

procedure TfrmMain.btnKeyUnlockClick(Sender: TObject);
var
  Line: TFidoLine;
  Info: TFidoKeyInfo;
  Err: string;
  Status: byte;
begin
  if not FLocked then
    Exit;
  FKeyAsked := True;
  if not OpenOneKey(Line, Info) then
    Exit;
  try
    try
      FKeyLock := FVault.LockInFile;
    except
      on E: Exception do
      begin
        LockSays(E.Message);
        Exit;
      end;
    end;
    FKeyPin := '';
    if Info.HasPin and AnyKeyWantsPin(FKeyLock) and not AskKeyPin(Line, FKeyPin) then
      Exit;
    FKeyIndex := -1;
    if not RunWithTouch('Unlock with your security key', Line, @KeyWorkFind, Err, Status) then
    begin
      KeyTrouble('Unlock with your security key', Err, Status);
      Exit;
    end;
    if FKeyIndex < 0 then
    begin
      LockSays('That security key does not open this vault.');
      Exit;
    end;
    if not FLocked then
      Exit;
    try
      FVault.LoadWithKey(FKeyIndex, FKeySecret);
    except
      on E: Exception do
      begin
        LockSays(E.Message);
        Exit;
      end;
    end;
    WriteLog('Unlocked with a security key.');
    AfterUnlock;
  finally
    if Length(FKeySecret) > 0 then
      FillChar(FKeySecret[0], Length(FKeySecret), 0);
    FKeySecret := nil;
    FKeyPin := '';
    FKeyLock := Default(TVaultLock);
    Line.Free;
  end;
end;


// A new PIN on the key that is plugged in. The vault opens with it as before.
procedure TfrmMain.ChangeKeyPinAsked;
var
  Line: TFidoLine;
  Info: TFidoKeyInfo;
  OldPin, NewPin: string;
  Tries: integer;
  Ok: boolean;
begin
  if not OpenOneKey(Line, Info) then
    Exit;
  OldPin := '';
  NewPin := '';
  try
    Tries := -1;
    if Info.HasPin then
    try
      Tries := PinTriesLeft(Line);
    except
      on Exception do ;
    end;
    Inc(FDialogs);
    try
      Ok := AskNewKeyPinWindow(Info.HasPin, Tries, OldPin, NewPin) and not FLockDue;
    finally
      Dec(FDialogs);
    end;
    if not Ok then
      Exit;
    Screen.Cursor := crHourGlass;
    try
      try
        ChangeKeyPin(Line, OldPin, NewPin);
      except
        on E: EFidoKey do
        begin
          Screen.Cursor := crDefault;
          KeyTrouble('Security key', E.Message, E.Status);
          Exit;
        end;
      end;
    finally
      Screen.Cursor := crDefault;
    end;
    WriteLog('The PIN of a security key was changed.');
    Ask('Security key', 'The key has its new PIN. It opens the vault as before; use the new PIN from now on.', mtInformation, [mrOk, 'OK']);
  finally
    OldPin := '';
    NewPin := '';
    Line.Free;
  end;
end;

end.
