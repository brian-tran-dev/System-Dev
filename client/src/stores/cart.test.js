// RMIT University Vietnam
// Course: COSC2767|COSC2805 Systems Deployment and Operations
// Semester: 2026B
// Assessment: Assignment 2
// Author: YOUR TEAM
// ID: YOUR STUDENT IDS
// Created date: 21/08/2026
// Last modified: 21/08/2026
// Acknowledgement: RMIT Store repository documentation and official tool documentation; AI-assisted drafting with OpenAI Codex.

import { createPinia, setActivePinia } from 'pinia'
import { beforeEach, describe, expect, it, vi } from 'vitest'

import { orderApi } from '@/api'
import { STORAGE_KEYS } from '@/config'
import { useCartStore } from '@/stores/cart'

vi.mock('@/api', () => ({
  orderApi: {
    create: vi.fn()
  }
}))

function product(overrides = {}) {
  return {
    id: 1,
    name: 'RMIT Hoodie',
    slug: 'rmit-hoodie',
    price: '59.95',
    image_url: '/media/hoodie.jpg',
    brand_name: 'RMIT',
    quantity: 100,
    ...overrides
  }
}

describe('cart store', () => {
  beforeEach(() => {
    localStorage.clear()
    setActivePinia(createPinia())
    vi.clearAllMocks()
  })

  it('restores persisted items and tolerates corrupt storage', () => {
    localStorage.setItem(
      STORAGE_KEYS.cart,
      JSON.stringify([{ id: 7, price: '10.00', quantity: 2 }])
    )

    const restored = useCartStore()
    expect(restored.items).toEqual([{ id: 7, price: '10.00', quantity: 2 }])
    expect(restored.count).toBe(2)

    setActivePinia(createPinia())
    localStorage.setItem(STORAGE_KEYS.cart, 'not-json')
    expect(useCartStore().items).toEqual([])
  })

  it('adds products, merges duplicate lines, and enforces stock-based caps', () => {
    const cart = useCartStore()

    cart.add(product({ id: 1, quantity: 20 }), 3)
    cart.add(product({ id: 1, quantity: 20 }), 2)
    cart.add(product({ id: 2, price: '10.00', quantity: 80 }), 10)

    expect(cart.find(1).quantity).toBe(1)
    expect(cart.find(2).quantity).toBe(5)
    expect(cart.count).toBe(6)
    expect(cart.subtotal).toBeCloseTo(109.95)
    expect(JSON.parse(localStorage.getItem(STORAGE_KEYS.cart))).toEqual(cart.items)
  })

  it('clamps quantity changes and persists removals and clearing', () => {
    const cart = useCartStore()
    cart.add(product({ quantity: 600 }), 2)

    cart.setQuantity(1, 100)
    expect(cart.find(1).quantity).toBe(50)

    cart.setQuantity(1, 0)
    expect(cart.find(1).quantity).toBe(1)

    cart.remove(1)
    expect(cart.isEmpty).toBe(true)
    expect(localStorage.getItem(STORAGE_KEYS.cart)).toBe('[]')

    cart.add(product(), 2)
    cart.clear()
    expect(cart.items).toEqual([])
    expect(localStorage.getItem(STORAGE_KEYS.cart)).toBe('[]')
  })

  it('submits only product quantities and clears only after successful checkout', async () => {
    const cart = useCartStore()
    const payment = { card_number: '4242424242424242' }
    cart.add(product({ id: 9 }), 3)
    orderApi.create.mockResolvedValueOnce({ data: { id: 123 } })

    await expect(cart.checkout(payment)).resolves.toEqual({ id: 123 })
    expect(orderApi.create).toHaveBeenCalledWith(
      [{ product: 9, quantity: 3 }],
      payment
    )
    expect(cart.isEmpty).toBe(true)

    cart.add(product({ id: 10 }), 2)
    orderApi.create.mockRejectedValueOnce(new Error('payment declined'))

    await expect(cart.checkout(payment)).rejects.toThrow('payment declined')
    expect(cart.find(10).quantity).toBe(2)
  })
})
