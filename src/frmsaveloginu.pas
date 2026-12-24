unit frmsaveloginu;

{$mode ObjFPC}{$H+}

// Makes a password for a page and saves the login typed into it. While somebody
// signs up it stays beside the browser, takes the user name from the page and has the password at
// hand for every box that wants it.

interface

uses
  Classes, SysUtils, Forms, Controls, StdCtrls, ExtCtrls, ComCtrls, Buttons, Graphics, Types, InkEdit, LoginWatch;

type
  // What the window of the browser takes up now; empty when it is not there.
  TBrowserPlace = function: TRect of object;
  TMakePassword = function(Length: integer; Symbols: boolean): string of object;
  // False when it did not get into the page.
  TUsePassword = function(const APassword: string): boolean of object;
  // False when it could not be saved.
  TSaveLogin = function(const Login: TTypedLogin; const APassword: string): boolean of object;

  { TfrmSaveLogin }

  TfrmSaveLogin = class(TForm)
    btnAgain: TButton;
    btnChange: TButton;
    btnHelp: TSpeedButton;
    btnNever: TButton;
    btnNotYet: TButton;
    tmrFollow: TTimer;
    btnSave: TButton;
    chkShow: TCheckBox;
    chkSymbols: TCheckBox;
    edtPassword: TInkEdit;
    edtTitle: TInkEdit;
    edtURL: TInkEdit;
    edtUser: TInkEdit;
    lblLength: TLabel;
    lblPassword: TLabel;
    lblState: TLabel;
    lblStrength: TLabel;
    lblTitle: TLabel;
    lblURL: TLabel;
    lblUser: TLabel;
    pbHead: TPaintBox;
    pbStrength: TPaintBox;
    pnlButtons: TPanel;
    pnlMake: TPanel;
    pnlPassword: TPanel;
    pnlShow: TPanel;
    pnlSite: TPanel;
    pnlUser: TPanel;
    trkLength: TTrackBar;
    procedure btnAgainClick(Sender: TObject);
    procedure btnChangeClick(Sender: TObject);
    procedure btnHelpClick(Sender: TObject);
    procedure btnNeverClick(Sender: TObject);
    procedure btnNotYetClick(Sender: TObject);
    procedure btnSaveClick(Sender: TObject);
    procedure chkShowChange(Sender: TObject);
    procedure edtKeyPress(Sender: TObject; var Key: char);
    procedure edtPasswordChange(Sender: TObject);
    procedure edtPasswordGetCharAttrs(Sender: TObject; AIndex: integer; const AChar: string; var AColor: TColor; var AStyle: TFontStyles);
    procedure edtSiteChange(Sender: TObject);
    procedure edtUserChange(Sender: TObject);
    procedure FormHide(Sender: TObject);
    procedure pbHeadPaint(Sender: TObject);
    procedure pbStrengthPaint(Sender: TObject);
    procedure tmrFollowTimer(Sender: TObject);
  private
    FBrowser: TRect;        // where it was
    FOnPlace: TBrowserPlace;
    FOtherSite: string;
    FCodeSetup: string;
    FLogin: TTypedLogin;
    FFollowing: boolean;
    FOwnName: boolean;      // typed here, so the page has no say anymore
    FOwnTitle: boolean;
    FOwnURL: boolean;
    FOnSave: TSaveLogin;
    FOnNever: TNotifyEvent;
    FMaking: boolean;
    FUsed: string;          // in the page already, while another one is chosen
    FOnMake: TMakePassword;
    FOnUse: TUsePassword;
    function GetPassword: string;
    function GetSavedTitle: string;
    function GetSavedURL: string;
    procedure SetOtherSite(const URL: string);
    procedure SetMaking(Value: boolean);
    procedure Ask(const Question: string; Final: boolean);
  public
    // Comes up beside Window. Without a password it has to be typed here.
    procedure Offer(const ALogin: TTypedLogin; const APassword: string; const Window: TRect);
    // Takes the user name of the page, if it is the same site.
    procedure Follow(const ALogin: TTypedLogin);
    function IsFor(const ALogin: TTypedLogin): boolean;
    function IsHere(const URL: string): boolean;
    // The form was sent. SignedIn when it was one to sign in with this login,
    // Another when the vault has the login with another password.
    procedure Sent(SignedIn, Another: boolean);
    // Chooses a password, at first or in place of the one in the page.
    procedure Another;
    procedure SetMaker(Length: integer; Symbols: boolean);
    property Making: boolean read FMaking;
    // What is in the page, or empty.
    property Password: string read GetPassword;
    property OnMake: TMakePassword read FOnMake write FOnMake;
    property OnUse: TUsePassword read FOnUse write FOnUse;
    // The address of a page elsewhere that the login was used on to sign in.
    property OtherSite: string read FOtherSite write SetOtherSite;
    property SavedTitle: string read GetSavedTitle;
    property SavedURL: string read GetSavedURL;
    // The setup key for one-time codes that the page showed, saved with the rest.
    property CodeSetup: string read FCodeSetup write FCodeSetup;
    // Changed by hand, so they count for a login that is known already.
    property OwnTitle: boolean read FOwnTitle;
    property OwnURL: boolean read FOwnURL;
    property OnPlace: TBrowserPlace read FOnPlace write FOnPlace;
    property Login: TTypedLogin read FLogin;
    property OnSave: TSaveLogin read FOnSave write FOnSave;
    // Not to be asked about this site again.
    property OnNever: TNotifyEvent read FOnNever write FOnNever;
  end;

implementation

uses
  Math, SiteMatch, ListStyle, StrengthBar, frmhelpu;

  {$R *.lfm}

const
  // of the window and of its heading
  Titles: array[boolean] of string = ('Save the login', 'A new password');

procedure TfrmSaveLogin.Offer(const ALogin: TTypedLogin; const APassword: string; const Window: TRect);
const
  Gap = 12;
var
  Area: TRect;
  X: integer;
begin
  FLogin := ALogin;
  FOwnName := False;
  FFollowing := True;
  edtUser.Text := ALogin.UserName;
  edtTitle.Text := HostOf(ALogin.URL);
  edtURL.Text := SiteOf(ALogin.URL);
  FFollowing := False;
  FOwnTitle := False;
  FOwnURL := False;
  chkShow.Checked := False;
  FUsed := '';
  SetMaking(False);
  edtPassword.Text := APassword;
  FOtherSite := '';
  FCodeSetup := '';
  FBrowser := Window;
  Ask('Save it now, or when you are done signing up.', False);
  Area := Screen.MonitorFromRect(Window).WorkareaRect;
  // beside the window when there is room, else in its corner
  X := Window.Right + Gap;
  if X + Width > Area.Right then
    X := Window.Left - Width - Gap;
  if X < Area.Left then
    X := Window.Right - Width - Gap;
  SetBounds(EnsureRange(X, Area.Left, Max(Area.Left, Area.Right - Width)), EnsureRange(Window.Top + 4 * Gap, Area.Top, Max(Area.Top, Area.Bottom - Height)),
    Width, Height);
  Show;
  tmrFollow.Enabled := True;
  if (APassword = '') and edtPassword.CanFocus then
    edtPassword.SetFocus;
end;

function TfrmSaveLogin.IsFor(const ALogin: TTypedLogin): boolean;
begin
  Result := IsHere(ALogin.URL);
end;

function TfrmSaveLogin.IsHere(const URL: string): boolean;
begin
  Result := (SiteScore(HostOf(URL), HostOf(FLogin.URL)) > 0) or ((FOtherSite <> '') and (HostOf(URL) = HostOf(FOtherSite)));
end;

procedure TfrmSaveLogin.Follow(const ALogin: TTypedLogin);
begin
  if FOwnName or (ALogin.UserName = '') or not IsFor(ALogin) then
    Exit;
  FFollowing := True;
  edtUser.Text := ALogin.UserName;
  FFollowing := False;
end;

function TfrmSaveLogin.GetPassword: string;
begin
  if FMaking then
    Result := FUsed
  else
    Result := edtPassword.Text;
end;

function TfrmSaveLogin.GetSavedTitle: string;
begin
  Result := Trim(edtTitle.Text);
  if Result = '' then
    Result := HostOf(SavedURL);
end;

function TfrmSaveLogin.GetSavedURL: string;
begin
  Result := Trim(edtURL.Text);
  if Result = '' then
    Result := SiteOf(FLogin.URL);
end;

// Where one signs in is the address to keep.
procedure TfrmSaveLogin.SetOtherSite(const URL: string);
begin
  FOtherSite := URL;
  if FOwnURL then
    Exit;
  FFollowing := True;
  edtURL.Text := SiteOf(URL);
  FFollowing := False;
end;

procedure TfrmSaveLogin.edtSiteChange(Sender: TObject);
begin
  if FFollowing then
    Exit;
  FOwnTitle := FOwnTitle or (Sender = edtTitle);
  FOwnURL := FOwnURL or (Sender = edtURL);
end;

// The same window for both, so it stays the one thing to look at.
procedure TfrmSaveLogin.SetMaking(Value: boolean);
var
  Shown: array of TControl;
  Part: TControl;
  H: integer;
begin
  FMaking := Value;
  Caption := Titles[Value];
  pnlMake.Visible := Value;
  pnlSite.Visible := not Value;
  pnlUser.Visible := not Value;
  pnlShow.Visible := not Value;
  lblPassword.Visible := not Value;
  chkShowChange(nil);
  // from the top down, as the order is lost while some are hidden
  Shown := [pbHead, lblState, pnlSite, pnlUser, pnlPassword, pnlShow, pnlMake, pnlButtons];
  H := 0;
  DisableAlign;
  for Part in Shown do
    if Part.Visible then
    begin
      Part.Top := H + Part.BorderSpacing.Top;
      Inc(H, Part.Height + Part.BorderSpacing.Top);
    end;
  EnableAlign;
  ClientHeight := H;
  pbHead.Invalidate;
end;

procedure TfrmSaveLogin.SetMaker(Length: integer; Symbols: boolean);
begin
  FFollowing := True;
  trkLength.Position := Length;
  chkSymbols.Checked := Symbols;
  FFollowing := False;
end;

procedure TfrmSaveLogin.Another;
begin
  if not FMaking then
    FUsed := edtPassword.Text;
  SetMaking(True);
  Ask('Pick one you like. Agneta types it into the page.', False);
  // 0 leaves a length the slider does not have
  edtPassword.Text := FOnMake(0, chkSymbols.Checked);
end;

procedure TfrmSaveLogin.btnChangeClick(Sender: TObject);
begin
  Another;
end;

procedure TfrmSaveLogin.btnAgainClick(Sender: TObject);
begin
  if FFollowing then
    Exit;
  if Sender = trkLength then
    edtPassword.Text := FOnMake(trkLength.Position, chkSymbols.Checked)
  else
    edtPassword.Text := FOnMake(0, chkSymbols.Checked);
end;

procedure TfrmSaveLogin.edtPasswordChange(Sender: TObject);
begin
  lblStrength.Caption := StrengthText(edtPassword.Text);
  pbStrength.Invalidate;
end;

procedure TfrmSaveLogin.edtPasswordGetCharAttrs(Sender: TObject; AIndex: integer; const AChar: string; var AColor: TColor; var AStyle: TFontStyles);
begin
  // dots all look alike
  if edtPassword.PasswordChar = #0 then
    AColor := CharColor(AChar, AColor);
end;

procedure TfrmSaveLogin.pbStrengthPaint(Sender: TObject);
begin
  DrawStrength(pbStrength, edtPassword.Text);
end;

procedure TfrmSaveLogin.pbHeadPaint(Sender: TObject);
begin
  pbHead.Canvas.Font.Assign(Font);
  DrawHead(pbHead.Canvas, pbHead.ClientRect, Titles[FMaking], HostOf(FLogin.URL));
end;

// A final question has an answer that keeps the window.
procedure TfrmSaveLogin.Ask(const Question: string; Final: boolean);
begin
  lblState.Caption := Question;
  btnNotYet.Visible := Final or FMaking;
  btnNever.Visible := not btnNotYet.Visible;
  btnNotYet.Caption := 'Not yet';
  if FMaking then
  begin
    btnNotYet.Caption := 'Cancel';
    btnSave.Caption := 'Use this password';
  end
  else if Final then
    btnSave.Caption := 'Yes, save it'
  else
    btnSave.Caption := 'Save';
end;

procedure TfrmSaveLogin.Sent(SignedIn, Another: boolean);
begin
  // sent without the one that is still being chosen
  if FMaking then
  begin
    SetMaking(False);
    edtPassword.Text := FUsed;
  end;
  if (edtPassword.Text = '') and Another then
    Ask('This password is not the one that is saved. Type it once more to keep the new one.', False)
  else if edtPassword.Text = '' then
    Ask('Type the password once more to save it.', False)
  else if SignedIn then
    Ask('You signed in with it. Save it now?', True)
  else
    Ask('Was the account made, and the email confirmed if the site asked for it?', True);
end;

procedure TfrmSaveLogin.btnNotYetClick(Sender: TObject);
begin
  if FMaking then
  begin
    if FUsed = '' then
      Hide
    else
    begin
      SetMaking(False);
      edtPassword.Text := FUsed;
      Ask('Save it now, or when you are done signing up.', False);
    end;
    Exit;
  end;
  Ask('It stays here. At the next login box Agneta offers it to try.', False);
end;

// Stays where it is seen from the browser, also after it was moved by hand.
procedure TfrmSaveLogin.tmrFollowTimer(Sender: TObject);
var
  Now: TRect;
begin
  if not Assigned(FOnPlace) then
    Exit;
  Now := FOnPlace();
  if Now.IsEmpty or (Now.TopLeft = FBrowser.TopLeft) then
    Exit;
  SetBounds(Left + Now.Left - FBrowser.Left, Top + Now.Top - FBrowser.Top, Width, Height);
  MakeFullyVisible;
  FBrowser := Now;
end;

procedure TfrmSaveLogin.edtUserChange(Sender: TObject);
begin
  if not FFollowing then
    FOwnName := True;
  FLogin.UserName := Trim(edtUser.Text);
end;

procedure TfrmSaveLogin.chkShowChange(Sender: TObject);
begin
  if chkShow.Checked or FMaking then
    edtPassword.PasswordChar := #0
  else
    edtPassword.PasswordChar := '*';
end;

procedure TfrmSaveLogin.btnSaveClick(Sender: TObject);
var
  Chosen: string;
begin
  if FMaking then
  begin
    Chosen := edtPassword.Text;
    if (Chosen = '') or not FOnUse(Chosen) or not Visible then
      Exit;
    SetMaking(False);
    edtPassword.Text := Chosen;
    Ask('It is in the page. Finish signing up, and save it here.', False);
    Exit;
  end;
  if edtPassword.Text = '' then
  begin
    Ask('Type the password once more to save it.', False);
    edtPassword.SetFocus;
    Exit;
  end;
  if FOnSave(FLogin, edtPassword.Text) then
    Hide
  else
    lblState.Caption := 'The login could not be saved. The Agneta window says why.';
end;

procedure TfrmSaveLogin.btnHelpClick(Sender: TObject);
begin
  if FMaking then
    Explain(htGenerator, btnHelp)
  else
    Explain(htSaveLogin, btnHelp);
end;

procedure TfrmSaveLogin.btnNeverClick(Sender: TObject);
begin
  Hide;
  if Assigned(FOnNever) then
    FOnNever(Self);
end;

procedure TfrmSaveLogin.edtKeyPress(Sender: TObject; var Key: char);
begin
  if Key = #13 then
  begin
    Key := #0;
    btnSaveClick(nil);
  end
  else if Key = #27 then
  begin
    Key := #0;
    if FMaking then
      btnNotYetClick(nil)
    else
      Hide;
  end;
end;

procedure TfrmSaveLogin.FormHide(Sender: TObject);
begin
  tmrFollow.Enabled := False;
  edtPassword.Text := '';
  FUsed := '';
  FCodeSetup := '';
end;

end.
