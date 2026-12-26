unit frmtouchkeyu;

{$mode objfpc}{$H+}

// Talks to a security key in a thread while it waits for a finger, and says
// when to touch it. Cancel ends the wait.

interface

uses
  Classes, SysUtils, Forms, Controls, StdCtrls, ExtCtrls, FidoKeys;

type
  // The talk with the key; runs in the thread.
  TKeyWork = procedure(Line: TFidoLine) of object;

  { TfrmTouchKey }

  TfrmTouchKey = class(TForm)
    btnCancel: TButton;
    lblTitle: TLabel;
    lblText: TLabel;
    tmrPoll: TTimer;
    procedure btnCancelClick(Sender: TObject);
    procedure FormCloseQuery(Sender: TObject; var CanClose: boolean);
    procedure tmrPollTimer(Sender: TObject);
  private
    FThread: TThread;
    FLine: TFidoLine;
  end;

// Runs Work on the key behind Line. True when it went through; otherwise
// AError says why ('' when canceled) and AStatus is what the key answered.
function RunWithTouch(const ATitle: string; Line: TFidoLine; Work: TKeyWork; out AError: string; out AStatus: byte): boolean;

implementation

uses
  WindowPlace;

  {$R *.lfm}

type
  TKeyThread = class(TThread)
  private
    FLine: TFidoLine;
    FWork: TKeyWork;
  public
    Error: string;
    Status: byte;
    constructor Create(Line: TFidoLine; Work: TKeyWork);
    procedure Execute; override;
  end;

constructor TKeyThread.Create(Line: TFidoLine; Work: TKeyWork);
begin
  FLine := Line;
  FWork := Work;
  inherited Create(False);
end;

procedure TKeyThread.Execute;
begin
  try
    FWork(FLine);
  except
    on E: EFidoKey do
    begin
      Status := E.Status;
      Error := E.Message;
    end;
    on E: Exception do
      Error := E.Message;
  end;
end;

function RunWithTouch(const ATitle: string; Line: TFidoLine; Work: TKeyWork; out AError: string; out AStatus: byte): boolean;
var
  Dlg: TfrmTouchKey;
begin
  Dlg := TfrmTouchKey.Create(nil);
  try
    Dlg.lblTitle.Caption := ATitle;
    Dlg.FLine := Line;
    Dlg.FThread := TKeyThread.Create(Line, Work);
    PlaceQuestion(Dlg);
    Dlg.ShowModal;
    Dlg.FThread.WaitFor;
    AError := TKeyThread(Dlg.FThread).Error;
    AStatus := TKeyThread(Dlg.FThread).Status;
    if AStatus = FidoCanceled then
      AError := '';
    Result := (AError = '') and (AStatus = 0);
    Dlg.FThread.Free;
  finally
    Dlg.Free;
  end;
end;

{ TfrmTouchKey }

procedure TfrmTouchKey.tmrPollTimer(Sender: TObject);
begin
  if FThread.Finished then
  begin
    tmrPoll.Enabled := False;
    ModalResult := mrOk;
    Exit;
  end;
  if FLine.WantsTouch then
    lblText.Caption := 'Touch your security key now. It blinks while it waits.'
  else
    lblText.Caption := 'Talking to the security key...';
end;

procedure TfrmTouchKey.btnCancelClick(Sender: TObject);
begin
  FLine.Cancel;
  btnCancel.Enabled := False;
end;

procedure TfrmTouchKey.FormCloseQuery(Sender: TObject; var CanClose: boolean);
begin
  // the window goes only when the thread is done with the key
  CanClose := FThread.Finished;
  if not CanClose then
    btnCancelClick(nil);
end;

end.
