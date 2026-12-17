unit VaultOpener;

{$mode ObjFPC}{$H+}

// Opens the vault file in a vault of its own, as the key from the password
// takes a while and the window should not stand still.

interface

uses
  Classes, SysUtils, VaultStore;

type

  { TVaultOpener }

  TVaultOpener = class(TThread)
  private
    FFileName, FPassword, FError: string;
    FWrong: boolean;
    FVault: TVault;
  protected
    procedure Execute; override;
  public
    constructor Create(const AFileName, APassword: string);
    destructor Destroy; override;
    property FileName: string read FFileName;
    // These are there once it has finished. Error is empty when it opened.
    property Error: string read FError;
    // It was the password.
    property Wrong: boolean read FWrong;
    property Vault: TVault read FVault;
  end;

implementation

uses
  VaultCrypt;

constructor TVaultOpener.Create(const AFileName, APassword: string);
begin
  FFileName := AFileName;
  FPassword := APassword;
  inherited Create(False);
end;

destructor TVaultOpener.Destroy;
begin
  FVault.Free;
  inherited Destroy;
end;

procedure TVaultOpener.Execute;
begin
  FVault := TVault.Create(FFileName);
  try
    FVault.Load(FPassword);
  except
    on E: EVaultLocked do
    begin
      FWrong := True;
      FError := E.Message;
    end;
    on E: Exception do
      FError := E.Message;
  end;
  FPassword := '';
end;

end.
