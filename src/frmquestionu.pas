unit frmquestionu;

{$mode objfpc}{$H+}

// A question or a message, as wide as Agneta's own window.

interface

uses
  Classes, SysUtils, Math, LCLType, Forms, Controls, Graphics, StdCtrls, ExtCtrls, Dialogs, ScrollPlace;

type

  { TfrmQuestion }

  TfrmQuestion = class(TForm)
    lblText: TLabel;
    lblTitle: TLabel;
    pnlButtons: TPanel;
    scrText: TScrollBox;
    procedure FormKeyDown(Sender: TObject; var Key: word; Shift: TShiftState);
    procedure FormShow(Sender: TObject);
  private
    FButtons: array of TButton;
    // the window that asked, to stand over
    FAsker: TCustomForm;
    procedure Arrange;
  end;

// Buttons as QuestionDlg takes them: results, each with a caption or without.
// The first one is the default, but for a warning it is Cancel. Escape and
// closing the window give mrCancel.
function AskQuestion(const ATitle, AText: string; Kind: TMsgDlgType; Buttons: array of const): TModalResult;

implementation

uses
  WindowPlace;

  {$R *.lfm}

function AskQuestion(const ATitle, AText: string; Kind: TMsgDlgType; Buttons: array of const): TModalResult;
var
  Dlg: TfrmQuestion;
  I: integer;
  B, First: TButton;
begin
  Dlg := TfrmQuestion.Create(nil);
  try
    Dlg.lblTitle.Caption := ATitle;
    Dlg.lblText.Caption := AText;
    for I := 0 to High(Buttons) do
      if Buttons[I].VType = vtInteger then
      begin
        B := TButton.Create(Dlg);
        B.Parent := Dlg.pnlButtons;
        B.ModalResult := Buttons[I].VInteger;
        B.Caption := 'OK';
        if B.ModalResult = mrCancel then
          B.Caption := 'Cancel';
        B.TabOrder := Length(Dlg.FButtons);
        Insert(B, Dlg.FButtons, Length(Dlg.FButtons));
      end
      else
        Dlg.FButtons[High(Dlg.FButtons)].Caption := ansistring(Buttons[I].VAnsiString);
    First := Dlg.FButtons[0];
    if Kind = mtWarning then
      for B in Dlg.FButtons do
        if B.ModalResult = mrCancel then
          First := B;
    First.Default := True;
    Dlg.ActiveControl := First;
    Dlg.FAsker := Screen.ActiveCustomForm;
    Result := Dlg.ShowModal;
  finally
    Dlg.Free;
  end;
end;

{ TfrmQuestion }

procedure TfrmQuestion.FormShow(Sender: TObject);
begin
  Arrange;
end;

// The main button is at the right, the others left of it. When they do not
// fit beside each other they go below one another, the main one on top.
procedure TfrmQuestion.Arrange;
var
  I, W, H, Widest, Gap, Edge, Room: integer;
  MainWindow: TCustomForm;
begin
  Gap := Scale96ToForm(8);
  Edge := Scale96ToForm(16);
  // over the window that asked: the main one, or one such as the files
  MainWindow := FAsker;
  if (MainWindow = nil) or not MainWindow.IsVisible then
    MainWindow := Application.MainForm;
  if (MainWindow <> nil) and MainWindow.IsVisible then
    Width := EnsureRange(MainWindow.Width - Scale96ToForm(32), Scale96ToForm(300), Scale96ToForm(400));
  Room := ClientWidth - 2 * Edge;

  Widest := Scale96ToForm(88);
  for I := 0 to High(FButtons) do
  begin
    W := 0;
    H := 0;
    FButtons[I].GetPreferredSize(W, H);
    Widest := Max(Widest, W + Scale96ToForm(12));
  end;
  H := Scale96ToForm(40);
  if Length(FButtons) * (Widest + Gap) - Gap <= Room then
  begin
    for I := 0 to High(FButtons) do
      FButtons[I].SetBounds(ClientWidth - Edge - (I + 1) * Widest - I * Gap, Gap, Widest, H);
    pnlButtons.Height := H + Gap + Edge;
  end
  else
  begin
    for I := 0 to High(FButtons) do
      FButtons[I].SetBounds(Edge, Gap + I * (H + Gap), Room, H);
    pnlButtons.Height := Length(FButtons) * (H + Gap) + Edge;
  end;

  // a long list scrolls
  lblText.Constraints.MaxWidth := Room;
  lblText.Constraints.MinWidth := Room;
  W := 0;
  H := 0;
  lblText.GetPreferredSize(W, H);
  H := Min(H, Screen.WorkAreaHeight * 2 div 3);
  ClientHeight := scrText.Top + H + Gap + pnlButtons.Height;
  if (MainWindow <> nil) and MainWindow.IsVisible then
    SetBounds(MainWindow.Left + (MainWindow.Width - Width) div 2, MainWindow.Top + Max(0, (MainWindow.Height - Height) div 2), Width, Height);
  PlaceQuestion(Self);
end;

procedure TfrmQuestion.FormKeyDown(Sender: TObject; var Key: word; Shift: TShiftState);
begin
  if Key <> VK_ESCAPE then
    Exit;
  Key := 0;
  ModalResult := mrCancel;
end;

end.
