unit frmkeypinu;

{$mode ObjFPC}{$H+}

// Asks for the PIN of a security key, or for a new one, in a window over
// Agneta's own.

interface

uses
  Classes, SysUtils, Forms, Controls, StdCtrls, ExtCtrls, Dialogs, InkEdit, InfoBar;

type

  { TfrmKeyPin }

  TfrmKeyPin = class(TForm)
    btnCancel: TButton;
    btnOk: TButton;
    edtOld: TInkEdit;
    edtNew: TInkEdit;
    edtAgain: TInkEdit;
    lblTitle: TLabel;
    lblHint: TLabel;
    lblOld: TLabel;
    lblNew: TLabel;
    lblAgain: TLabel;
    pnlTop: TPanel;
    pnlOld: TPanel;
    pnlNew: TPanel;
    pnlAgain: TPanel;
    pnlInfo: TPanel;
    pnlLowBtns: TPanel;
    procedure btnOkClick(Sender: TObject);
    procedure EditKeyPress(Sender: TObject; var Key: char);
    procedure FormCreate(Sender: TObject);
    procedure FormShow(Sender: TObject);
  private
    FBar: TInfoBar;
    FNewPin: boolean;
    procedure Fit;
    procedure Complain(const Words: string; Edit: TInkEdit);
  public
    procedure WipeFields;
  end;

// The PIN of the key. Tries is how many it has left, or -1 when not known.
function AskKeyPinWindow(Tries: integer; out Pin: string): boolean;
// The PIN the key has now, when it has one, and the new one, checked for its
// length and typed twice.
function AskNewKeyPinWindow(HasPin: boolean; Tries: integer; out OldPin, NewPin: string): boolean;

const
  ShortestPin = 4;
  LongestPin = 63;

implementation

uses
  WindowPlace;

  {$R *.lfm}

function TriesText(Tries: integer): string;
begin
  if (Tries >= 0) and (Tries <= 3) then
    Result := Format(' It has %d tries left; after that it locks for good.', [Tries])
  else
    Result := '';
end;

function AskKeyPinWindow(Tries: integer; out Pin: string): boolean;
var
  Dlg: TfrmKeyPin;
begin
  Pin := '';
  Dlg := TfrmKeyPin.Create(nil);
  try
    Dlg.lblTitle.Caption := 'The PIN of your security key';
    Dlg.lblHint.Caption := 'The PIN you chose for the key itself, not the master password.' + TriesText(Tries);
    Dlg.lblOld.Caption := 'PIN';
    Dlg.pnlNew.Visible := False;
    Dlg.pnlAgain.Visible := False;
    PlaceQuestion(Dlg);
    Result := Dlg.ShowModal = mrOk;
    if Result then
      Pin := Dlg.edtOld.Text;
  finally
    Dlg.WipeFields;
    Dlg.Free;
  end;
end;

function AskNewKeyPinWindow(HasPin: boolean; Tries: integer; out OldPin, NewPin: string): boolean;
var
  Dlg: TfrmKeyPin;
begin
  OldPin := '';
  NewPin := '';
  Dlg := TfrmKeyPin.Create(nil);
  try
    Dlg.FNewPin := True;
    Dlg.lblTitle.Caption := 'A new PIN for the key';
    if HasPin then
      Dlg.lblHint.Caption := 'The vault opens with the key as before; only the PIN you type changes.' + TriesText(Tries)
    else
      Dlg.lblHint.Caption := 'The key has no PIN yet. With one, a key that is lost or stolen opens nothing by itself.';
    Dlg.lblOld.Caption := 'The PIN it has now';
    Dlg.pnlOld.Visible := HasPin;
    Dlg.btnOk.Caption := 'Change the PIN';
    Result := Dlg.ShowModal = mrOk;
    if Result then
    begin
      OldPin := Dlg.edtOld.Text;
      NewPin := Dlg.edtNew.Text;
    end;
  finally
    Dlg.WipeFields;
    Dlg.Free;
  end;
end;

{ TfrmKeyPin }

procedure TfrmKeyPin.FormCreate(Sender: TObject);
begin
  FBar := TInfoBar.Create(Self);
  FBar.Control := pnlInfo;
  FBar.ShowCloseButton := False;
  WipeFields;
end;

procedure TfrmKeyPin.FormShow(Sender: TObject);
begin
  Fit;
  if pnlOld.Visible then
    edtOld.SetFocus
  else
    edtNew.SetFocus;
end;

// as tall as the rows that are shown
procedure TfrmKeyPin.Fit;
var
  Room: integer;
begin
  Room := pnlTop.Height + pnlInfo.Height + pnlInfo.BorderSpacing.Top + pnlLowBtns.Height + Scale96ToForm(8);
  if pnlOld.Visible then
    Inc(Room, pnlOld.Height);
  if pnlNew.Visible then
    Inc(Room, pnlNew.Height);
  if pnlAgain.Visible then
    Inc(Room, pnlAgain.Height);
  ClientHeight := Room;
end;

procedure TfrmKeyPin.Complain(const Words: string; Edit: TInkEdit);
begin
  FBar.Show(Words, mtWarning, [], 'check');
  Edit.SelectAll;
  Edit.SetFocus;
end;

procedure TfrmKeyPin.btnOkClick(Sender: TObject);
begin
  if pnlOld.Visible and (edtOld.Text = '') then
    Complain('Type the PIN of the key.', edtOld)
  else if FNewPin and ((Length(edtNew.Text) < ShortestPin) or (Length(edtNew.Text) > LongestPin)) then
    Complain(Format('A PIN has %d to %d characters.', [ShortestPin, LongestPin]), edtNew)
  else if FNewPin and (edtAgain.Text <> edtNew.Text) then
    Complain('The two new PINs are not the same.', edtAgain)
  else
    ModalResult := mrOk;
end;

procedure TfrmKeyPin.EditKeyPress(Sender: TObject; var Key: char);
begin
  if Key <> #13 then
    Exit;
  Key := #0;
  // Enter goes on to the next field, and from the last one on
  if (Sender = edtOld) and pnlNew.Visible then
    edtNew.SetFocus
  else if Sender = edtNew then
    edtAgain.SetFocus
  else
    btnOkClick(nil);
end;

procedure TfrmKeyPin.WipeFields;
begin
  edtOld.Text := '';
  edtNew.Text := '';
  edtAgain.Text := '';
end;

end.
