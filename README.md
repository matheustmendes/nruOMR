# Sistema de Presença (nruOMR)

Lê as folhas de presença escaneadas dos restaurantes e lança as presenças nas planilhas do Google Sheets.

## Como instalar no Windows

Você vai precisar de **internet** e da **senha de instalação**. Peça a senha ao responsável pelo sistema.

1. Nesta página, clique no botão verde **`<> Code`** e depois em **Download ZIP**.
2. Abra a pasta **Downloads**. Clique com o botão direito no arquivo `nruOMR-master.zip` e escolha **Extrair tudo...** e depois **Extrair**.
3. Na pasta que abriu, dê dois cliques em **`INSTALAR.bat`**.
   - Se aparecer *"O Windows protegeu o computador"*, clique em **Mais informações** e depois em **Executar assim mesmo**.
4. Espere. O instalador baixa e configura tudo sozinho, o que leva de 5 a 15 minutos.
   - Quando o Windows perguntar se deseja permitir alterações (para instalar o Tesseract), clique em **Sim**.
   - Quando ele pedir a **senha de instalação**, cole a senha que você recebeu e aperte Enter. Para colar, use o botão direito do mouse. A senha não aparece na tela enquanto você digita, e isso é normal.
5. Pronto. Para usar o sistema, dê dois cliques no ícone **Sistema de Presença** na Área de Trabalho.

O sistema fica instalado em `C:\Users\<seu usuário>\SistemaPresenca` e se atualiza sozinho toda vez que é aberto. Depois de instalar, você pode apagar a pasta e o ZIP baixados.

**Deu algum problema?** Rode o `INSTALAR.bat` de novo, porque ele continua de onde parou. Se o erro continuar, envie ao responsável o arquivo
`C:\Users\<seu usuário>\AppData\Local\SistemaPresenca\instalacao.log`.

## Para quem mantém o sistema

O repositório é **público**. Por isso, a credencial do Google Sheets fica no repositório apenas cifrada, no arquivo `instalador/credentials_sheets.json.enc`. O arquivo `credentials_sheets.json` em si **nunca** deve ser commitado.

Para gerar ou trocar a senha de instalação (precisa ter o `credentials_sheets.json` na raiz do projeto):

```bash
python instalador/credenciais.py cifrar      # gera uma senha aleatória e mostra na tela
git add instalador/credentials_sheets.json.enc && git commit -m "Atualiza credencial cifrada"
```

Ao trocar a senha, as máquinas que já estão instaladas continuam funcionando. Se a **chave** vazar, trocar a senha não adianta: crie uma chave nova na conta de serviço do Google Cloud, revogue a antiga e rode o `cifrar` de novo.
