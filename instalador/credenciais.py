"""
credenciais.py

Cifra e decifra o credentials_sheets.json (chave da conta de serviço do
Google Sheets) para que ele possa ir junto no repositório, que é PÚBLICO.

O arquivo cifrado (instalador/credentials_sheets.json.enc) fica no GitHub;
a senha NÃO. Quem instala recebe a senha por fora (WhatsApp, pessoalmente)
e o instalador do Windows chama `decifrar` com ela.

Como o arquivo cifrado é público, qualquer um pode tentar adivinhar a senha
offline à vontade. Por isso:
  - a chave é derivada com scrypt (caro em memória e CPU por tentativa);
  - a senha gerada por `cifrar` tem ~99 bits de entropia aleatória.
Não troque por uma senha "fácil de lembrar".

Uso (na máquina de quem mantém o sistema, com a credencial em mãos):

    python instalador/credenciais.py cifrar
        -> gera uma senha aleatória, mostra na tela e grava o .enc

    python instalador/credenciais.py cifrar --senha-propria
        -> pede a senha em vez de gerar

Trocar a senha (ex.: alguém que saiu da equipe tinha a antiga): basta rodar
`cifrar` de novo e commitar o .enc novo. Se a CHAVE em si vazou, a senha não
resolve: gere uma chave nova no Google Cloud e revogue a antiga.

Usado pelo instalador:

    python instalador/credenciais.py decifrar --destino credentials_sheets.json
        (senha lida da variável de ambiente NRUOMR_SENHA, ou perguntada)

Códigos de saída de `decifrar`: 0 ok, 2 senha errada, 1 outro erro.
"""

import argparse
import getpass
import json
import os
import secrets
import sys

PASTA = os.path.dirname(os.path.abspath(__file__))
RAIZ = os.path.dirname(PASTA)
ORIGEM_PADRAO = os.path.join(RAIZ, "credentials_sheets.json")
CIFRADO_PADRAO = os.path.join(PASTA, "credentials_sheets.json.enc")

MAGIC = b"NRUOMR1\0"
TAM_SAL = 16
TAM_NONCE = 12
# scrypt: ~128 MB de memória por tentativa
SCRYPT_N, SCRYPT_R, SCRYPT_P = 2 ** 17, 8, 1

# Sem letras/números que se confundem ao ler (0/o, 1/l/i).
ALFABETO_SENHA = "abcdefghjkmnpqrstuvwxyz23456789"
GRUPOS_SENHA, TAM_GRUPO = 5, 4


def _chave(senha, sal):
    from cryptography.hazmat.primitives.kdf.scrypt import Scrypt

    kdf = Scrypt(salt=sal, length=32, n=SCRYPT_N, r=SCRYPT_R, p=SCRYPT_P)
    return kdf.derive(senha.encode("utf-8"))


def _normalizar(senha):
    # Cópia do WhatsApp costuma trazer espaço/quebra de linha nas pontas.
    return senha.strip()


def gerar_senha():
    grupos = [
        "".join(secrets.choice(ALFABETO_SENHA) for _ in range(TAM_GRUPO))
        for _ in range(GRUPOS_SENHA)
    ]
    return "-".join(grupos)


def _validar_credencial(dados):
    info = json.loads(dados.decode("utf-8"))
    if info.get("type") != "service_account" or "client_email" not in info:
        raise ValueError("o arquivo não parece uma chave de conta de serviço do Google")
    return info


def cifrar(origem, destino, senha):
    from cryptography.hazmat.primitives.ciphers.aead import AESGCM

    with open(origem, "rb") as f:
        dados = f.read()
    _validar_credencial(dados)

    sal = os.urandom(TAM_SAL)
    nonce = os.urandom(TAM_NONCE)
    cifrado = AESGCM(_chave(_normalizar(senha), sal)).encrypt(nonce, dados, MAGIC)

    with open(destino, "wb") as f:
        f.write(MAGIC + sal + nonce + cifrado)


class SenhaErrada(Exception):
    pass


def decifrar(origem, destino, senha):
    from cryptography.exceptions import InvalidTag
    from cryptography.hazmat.primitives.ciphers.aead import AESGCM

    with open(origem, "rb") as f:
        bruto = f.read()
    if not bruto.startswith(MAGIC):
        raise ValueError(f"{origem} não é um arquivo de credencial cifrada reconhecido")

    pos = len(MAGIC)
    sal = bruto[pos:pos + TAM_SAL]
    pos += TAM_SAL
    nonce = bruto[pos:pos + TAM_NONCE]
    pos += TAM_NONCE

    try:
        dados = AESGCM(_chave(_normalizar(senha), sal)).decrypt(nonce, bruto[pos:], MAGIC)
    except InvalidTag:
        raise SenhaErrada()

    _validar_credencial(dados)

    temporario = destino + ".tmp"
    with open(temporario, "wb") as f:
        f.write(dados)
    os.replace(temporario, destino)


def _cmd_cifrar(args):
    if args.senha_propria:
        senha = getpass.getpass("Senha: ")
        if senha != getpass.getpass("Repita a senha: "):
            print("As senhas não conferem.", file=sys.stderr)
            return 1
        if len(_normalizar(senha)) < 16:
            print(
                "Senha curta demais (mínimo 16 caracteres). O arquivo cifrado é "
                "público, então uma senha fraca pode ser quebrada por força bruta.",
                file=sys.stderr,
            )
            return 1
    else:
        senha = gerar_senha()

    cifrar(args.origem, args.destino, senha)
    # Confere a ida e volta antes de alguém commitar um arquivo que não abre.
    decifrar(args.destino, args.destino + ".verificacao", senha)
    os.remove(args.destino + ".verificacao")

    print(f"Credencial cifrada em: {args.destino}")
    if not args.senha_propria:
        print()
        print("  SENHA DE INSTALAÇÃO (guarde num lugar seguro; ela não fica salva em lugar nenhum):")
        print()
        print(f"      {senha}")
        print()
    print("Agora faça commit do arquivo .enc. NUNCA commite o credentials_sheets.json.")
    return 0


def _cmd_decifrar(args):
    senha = os.environ.get("NRUOMR_SENHA")
    if senha is None:
        senha = getpass.getpass("Senha de instalação: ")
    try:
        decifrar(args.origem, args.destino, senha)
    except SenhaErrada:
        print("Senha incorreta.", file=sys.stderr)
        return 2
    except Exception as erro:  # noqa: BLE001 - mensagem vai pro usuário leigo
        print(f"Erro ao decifrar a credencial: {erro}", file=sys.stderr)
        return 1
    print("Credencial instalada.")
    return 0


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[1])
    sub = parser.add_subparsers(dest="comando", required=True)

    p_cif = sub.add_parser("cifrar", help="cifra credentials_sheets.json para o repositório")
    p_cif.add_argument("--origem", default=ORIGEM_PADRAO)
    p_cif.add_argument("--destino", default=CIFRADO_PADRAO)
    p_cif.add_argument("--senha-propria", action="store_true",
                       help="pedir a senha em vez de gerar uma aleatória")
    p_cif.set_defaults(func=_cmd_cifrar)

    p_dec = sub.add_parser("decifrar", help="recupera credentials_sheets.json a partir do .enc")
    p_dec.add_argument("--origem", default=CIFRADO_PADRAO)
    p_dec.add_argument("--destino", default=ORIGEM_PADRAO)
    p_dec.set_defaults(func=_cmd_decifrar)

    args = parser.parse_args(argv)
    return args.func(args)


if __name__ == "__main__":
    sys.exit(main())
