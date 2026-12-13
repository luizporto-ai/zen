// Ponte entre o app Swift e o núcleo. Tudo entra e sai como JSON por uma porta só, VF.chamar(nome, argsJSON),
// pra o lado Swift não precisar converter tipo nenhum (a resposta vem sempre como {"v": ...}). O estado do foco (o Contador) mora aqui dentro.
const P = {
  config: mesclar(null, PADRAO_MAC),
  contador: new Contador(),
  configurar(salvo) {
    P.config = mesclar(salvo, PADRAO_MAC);
    return P.config;
  },
  // sinais = { ligado, ativo, travado, dormindo, janela: { classe, nome } | null }; devolve o trecho que fechou
  atualizar(sinais, agora, fim) {
    return P.contador.atualizar(appAgora(sinais, P.config), agora, fim ?? agora);
  },
  segundosAbertos: (agora) => P.contador.segundosAbertos(agora),
  aberto(agora) {
    const a = P.contador.aberto;
    return a ? { inicio: a.inicio, fim: agora, app: a.app } : null;
  },
  recuperar: (salvo) => recuperar(salvo),
  paraLinha: (t) => paraLinha(t),
  resumo: (texto, tipo, agora) => resumo(lerTrechos(texto), tipo, agora),
  diasSeguidos: (texto, agora) => diasSeguidos(lerTrechos(texto), agora),
  somaEntre: (texto, a, b) => somaEntre(lerTrechos(texto), a, b),
  duracao: (seg) => duracao(seg),
  normalizar: (s) => normalizar(s),
  expandir: (sites) => expandir(sites),
  temBloco: (texto) => temBloco(texto),
  selo: () => SELO,
};
VF.chamar = (nome, args) => {
  if (typeof P[nome] !== 'function') throw new Error(`ponte: função desconhecida ${nome}`);
  const r = P[nome](...JSON.parse(args));
  return JSON.stringify({ v: r === undefined ? null : r }); // envelope: o Swift nunca decodifica um null solto
};
