function parseProducts() {
  const raw = (process.env.PAYMENT_PRODUCTS_JSON || '').toString().trim();
  if (raw) {
    try {
      const obj = JSON.parse(raw);
      if (obj && typeof obj === 'object') return obj;
    } catch (_) {}
  }
  return {
    credits100: { title: 'AI 聊天 100 次', credits: 100, price_cny: 9.9 },
    credits1000: { title: 'AI 聊天 1000 次', credits: 1000, price_cny: 79.9 }
  };
}

function listProducts() {
  const map = parseProducts();
  return Object.entries(map).map(([id, p]) => ({
    id,
    title: p.title || id,
    credits: parseInt(p.credits, 10) || 0,
    price_cny: parseFloat(p.price_cny) || 0
  })).filter((p) => p.credits > 0 && p.price_cny > 0);
}

function getProduct(productId) {
  const map = parseProducts();
  const p = map[productId];
  if (!p) return null;
  const credits = parseInt(p.credits, 10) || 0;
  const priceCny = parseFloat(p.price_cny) || 0;
  if (credits <= 0 || priceCny <= 0) return null;
  return {
    id: productId,
    title: p.title || productId,
    credits,
    price_cny: priceCny,
    amount_fen: Math.round(priceCny * 100)
  };
}

module.exports = { listProducts, getProduct };
