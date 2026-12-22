import faq from '../data/faq.json';

// Renders the shared frequently asked questions into the #faq section as expandable items.
export function renderFaq(root = document, items = faq.items) {
  const list = root.querySelector('[data-faq-list]');
  if (!list) return 0;
  list.replaceChildren(...items.map((item) => {
    const details = document.createElement('details');
    details.className = 'faq-item surface-card';
    details.id = `faq-${item.id}`;
    const summary = document.createElement('summary');
    summary.textContent = item.q.en;
    const answer = document.createElement('p');
    answer.textContent = item.a.en;
    details.append(summary, answer);
    return details;
  }));
  return items.length;
}

export const FAQ_ITEMS = faq.items;
