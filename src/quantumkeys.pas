unit QuantumKeys;

{$mode ObjFPC}{$H+}

// ML-KEM-1024 (FIPS 203), a way for two sides to get the same secret that
// also holds against quantum computers. The pairing uses it together with
// P-256, so both would have to be broken. The phone runs this unit too.

interface

uses
  Classes, SysUtils;

const
  KemSeedSize = 64;        // random, and kept by whoever is to open the secret
  KemPublicSize = 1568;
  KemSealedSize = 1568;

// What the other side needs. The same seed gives the same.
function KemPublic(const Seed: TBytes): TBytes;
// A new secret of 32 bytes, and what brings it to the owner of the seed. Raises
// when PublicKey is none.
procedure KemSend(const PublicKey: TBytes; out Secret, Sealed: TBytes);
// The secret again. When Sealed was changed it is another one, without a word.
function KemReceive(const Seed, Sealed: TBytes): TBytes;

implementation

uses
  VaultCrypt, ClpMlKemParameters, ClpIMlKemParameters, ClpMlKemEncapsulator, ClpMlKemDecapsulator, ClpIKemEncapsulator, ClpIKemDecapsulator,
  ClpParametersWithRandom, ClpIParametersWithRandom;

const
  SecretSize = 32;

function PrivateKey(const Seed: TBytes): IMlKemPrivateKeyParameters;
begin
  Result := TMlKemPrivateKeyParameters.FromSeed(TMlKemParameters.GetByName('ML-KEM-1024'), Seed);
end;

function KemPublic(const Seed: TBytes): TBytes;
begin
  Result := PrivateKey(Seed).GetPublicKeyEncoded;
end;

procedure KemSend(const PublicKey: TBytes; out Secret, Sealed: TBytes);
var
  Kind: IMlKemParameters;
  Sender: IKemEncapsulator;
begin
  Kind := TMlKemParameters.GetByName('ML-KEM-1024');
  Sender := TMlKemEncapsulator.Create(Kind);
  Sender.Init(TParametersWithRandom.Create(TMlKemPublicKeyParameters.FromEncoding(Kind, PublicKey), SecureRng) as IParametersWithRandom);
  Secret := nil;
  Sealed := nil;
  SetLength(Secret, SecretSize);
  SetLength(Sealed, KemSealedSize);
  Sender.Encapsulate(Sealed, 0, Length(Sealed), Secret, 0, Length(Secret));
end;

function KemReceive(const Seed, Sealed: TBytes): TBytes;
var
  Receiver: IKemDecapsulator;
begin
  Receiver := TMlKemDecapsulator.Create(TMlKemParameters.GetByName('ML-KEM-1024'));
  Receiver.Init(PrivateKey(Seed));
  Result := nil;
  SetLength(Result, SecretSize);
  Receiver.Decapsulate(Sealed, 0, Length(Sealed), Result, 0, Length(Result));
end;

end.
