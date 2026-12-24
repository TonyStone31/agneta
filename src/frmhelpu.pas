unit frmhelpu;

{$mode ObjFPC}{$H+}

// A small window with a few words about one thing, for the "?" buttons.

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, ExtCtrls, StdCtrls, LCLType, InkPage;

type
  THelpTopic = (htCodes, htGenerator, htAudit, htSaveLogin);

  // Lays its text out only when it is painted, and the height is wanted before.
  TInkPage = class(InkPage.TInkPage)
  public
    procedure Measure;
  end;

  { TfrmHelp }

  TfrmHelp = class(TForm)
    btnClose: TButton;
    pbHead: TPaintBox;
    pgText: TInkPage;
    pnlButtons: TPanel;
    procedure btnCloseClick(Sender: TObject);
    procedure FormDeactivate(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: word; Shift: TShiftState);
    procedure FormShow(Sender: TObject);
    procedure pbHeadPaint(Sender: TObject);
  private
    FTopic: THelpTopic;
  public
    procedure ShowTopic(Topic: THelpTopic; Near: TControl);
  end;

// Near is the button that was clicked.
procedure Explain(Topic: THelpTopic; Near: TControl);

implementation

uses
  Math, ListStyle;

  {$R *.lfm}

const
  Titles: array[THelpTopic] of string = ('One-time codes', 'Make a password', 'Check my passwords', 'Saving a login');
  Texts: array[THelpTopic] of string = (
    // htCodes
    '<p>Some sites ask for <b>6 digits from an app</b> after the password. Agneta is such an app: it makes the same digits as Google Authenticator ' +
    'or Aegis, without a server and without a network.</p>' + '<h3>Set one up</h3>' +
    '<ol><li>On the site, turn on two-step sign-in and choose <b>authenticator app</b>.</li>' + '<li>It shows a square <b>QR code</b>. Leave it on the screen.</li>' +
    '<li>Here, choose <b>Scan a QR code on the screen</b>.</li>' + '<li>Type the 6 digits into the site.</li></ol>' + '<h3>Good to know</h3>' +
    '<ul><li>At the next sign-in Agneta offers the digits at the box for them.</li>' + '<li>Keep the <b>backup codes</b> the site gives you, for example in a note here.</li>' +
    '<li>Codes from other apps come in with <b>From a file</b>.</li></ul>' +
    '<p class="warn">Password and codes are in one vault then. For mail and bank you may want the codes in another app.</p>',
    // htGenerator
    '<p>A password nobody can guess, and you need not remember it: Agneta types it in for you.</p>' + '<ul><li><b>Length</b> does the most. 20 is plenty.</li>' +
    '<li>A site that refuses it may not like <b>symbols</b>, or wants it shorter.</li>' +
    '<li>Take a <b>different one</b> for every site, so a leak on one opens no other.</li></ul>' +
    '<p>Passwords you copied or used stay in the list on this page, in case a sign-up went wrong.</p>',
    // htAudit
    '<p>These passwords should be changed, the most urgent first:</p>' +
    '<ul><li><b>Reused:</b> more than one login has the same password. A leak at one site opens the others.</li>' +
    '<li><b>Weak:</b> a computer guesses it quickly.</li>' + '<li><b>Old:</b> unchanged for longer than the settings allow.</li></ul>' +
    '<p>The key at the end of a row opens the page where that password is changed. The check is done on this computer alone.</p>',
    // htSaveLogin
    '<p>This window stays with the browser <b>until you are done signing up</b>.</p>' + '<ol><li>Fill in the page. The user name comes along by itself.</li>' +
    '<li>For every further password box, and when the page comes back empty, Agneta offers the same password again.</li>' +
    '<li>Is the account made? <b>Save</b>.</li></ol>' +
    '<p>Not sure yet? <b>Not yet</b> keeps it here. Sign in with it once: Agneta offers the new login there too, and then you save it.</p>' +
    '<p>Browsers do not reveal a password you type yourself, so type it here once more.</p>' +
    '<p><b>Never for this site</b> ends the questions for it. Settings, "Sites Agneta skips", takes that back.</p>');

var
  Window: TfrmHelp;

procedure TInkPage.Measure;
begin
  Layout;
end;

procedure Explain(Topic: THelpTopic; Near: TControl);
begin
  if Window = nil then
    Window := TfrmHelp.Create(Application);
  Window.ShowTopic(Topic, Near);
end;

procedure TfrmHelp.ShowTopic(Topic: THelpTopic; Near: TControl);
var
  Area, Place: TRect;
  H: integer;
begin
  FTopic := Topic;
  Place := GetParentForm(Near).BoundsRect;
  Area := Screen.MonitorFromRect(Place).WorkareaRect;
  // all of the text without a scroll bar, when there is room
  SetBounds(Place.Left + (Place.Width - Width) div 2, Place.Top + Scale96ToForm(40), Width, Height);
  Show;
  pgText.LoadHTML(Texts[Topic]);
  pgText.Measure;
  H := pbHead.Height + pgText.ContentHeight + pnlButtons.Height + Scale96ToForm(8);
  ClientHeight := Min(H, Area.Height - Scale96ToForm(60));
  Left := EnsureRange(Left, Area.Left, Max(Area.Left, Area.Right - Width));
  Top := EnsureRange(Top, Area.Top, Max(Area.Top, Area.Bottom - Height - Scale96ToForm(30)));
  pbHead.Invalidate;
end;

procedure TfrmHelp.FormShow(Sender: TObject);
begin
  btnClose.SetFocus;
end;

// A click anywhere else is done with reading.
procedure TfrmHelp.FormDeactivate(Sender: TObject);
begin
  Hide;
end;

procedure TfrmHelp.btnCloseClick(Sender: TObject);
begin
  Hide;
end;

procedure TfrmHelp.FormKeyDown(Sender: TObject; var Key: word; Shift: TShiftState);
begin
  if Key <> VK_ESCAPE then
    Exit;
  Key := 0;
  Hide;
end;

procedure TfrmHelp.pbHeadPaint(Sender: TObject);
begin
  pbHead.Canvas.Font.Assign(Font);
  DrawHead(pbHead.Canvas, pbHead.ClientRect, Titles[FTopic], 'In short');
end;

end.
