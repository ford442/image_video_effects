import { fireEvent, render, screen } from '@testing-library/react';
import { ShaderMegaMenu } from './ShaderMegaMenu';

it('says what 🔊 means for the option the arrow keys are on, not only in a tooltip', () => {
  Element.prototype.scrollIntoView ??= () => undefined;
  const option = (id: string, makesSound: boolean) => ({ id, name: id, coordinate: null, category: 'image', makesSound });
  render(<ShaderMegaMenu value="quiet" onChange={() => undefined} options={[option('quiet', false), option('chimes', true)]} />);
  fireEvent.click(screen.getByRole('button'));
  const search = screen.getByPlaceholderText('Search shaders...');
  fireEvent.change(search, { target: { value: 'chimes' } });
  fireEvent.keyDown(search, { key: 'ArrowDown' }); // None
  expect(screen.getByRole('status').textContent).toBe('');
  fireEvent.keyDown(search, { key: 'ArrowDown' });
  expect(screen.getByRole('status').textContent).toMatch(/^🔊 chimes: Makes sound\./);
  expect(screen.getByRole('img', { name: 'Makes sound' })).toBeTruthy();
});
