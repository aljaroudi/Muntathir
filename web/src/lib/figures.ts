import dataset from '@shared/figures/figures.json'
import schema from './figures-v1.schema.json'

type Claim = { citations?: { source_id: string }[]; notes?: string | Record<string, string> }

function legacyClaim<T extends Claim>(claim: T) {
  const notes = claim.notes
  return {
    ...claim,
    citations: claim.citations ?? [],
    ...(notes == null
      ? {}
      : {
          notes:
            typeof notes === 'string' ? notes : (notes.en ?? notes.ar ?? Object.values(notes)[0]),
        }),
  }
}

function legacyDate<T extends Claim & { year: number; month?: number; day?: number }>(date: T) {
  const { year, month, day, ...claim } = date
  return { calendar: 'hijri', ...legacyClaim(claim), start: { year, month, day } }
}

// Installed apps still consume the original string-note, required-citations contract.
export function legacyDataset(input = dataset) {
  const { browser_groups: _groups, ...source } = input
  const people = source.people
    .filter(person => 'verified' in person && person.verified === true)
    .map(person => {
      const {
        verified: _,
        gender: _gender,
        lineage_name: _lineage,
        birth,
        death,
        ...published
      } = person as typeof person & {
        verified?: boolean
        lineage_name?: Record<string, string>
      }
      return {
        ...published,
        birth_dates: birth.dates.map(legacyDate),
        death_dates: death.dates.map(legacyDate),
      }
    })
  const ids = new Set(people.map(person => person.id))
  const unions = source.unions
    .filter(union => union.partner_ids.every(id => ids.has(id)))
    .map(legacyClaim)
  const unionIDs = new Set(unions.map(union => union.id))
  const parentages = source.parentages
    .filter(
      claim =>
        ids.has(claim.child_id) &&
        [claim.father_id, claim.mother_id].every(id => id == null || ids.has(id)) &&
        (claim.union_id == null || unionIDs.has(claim.union_id))
    )
    .map(legacyClaim)
  const claims = [
    ...people.flatMap(person => [...person.birth_dates, ...person.death_dates]),
    ...unions,
    ...parentages,
  ]
  const sourceIDs = new Set(
    claims.flatMap(claim => claim.citations.map(citation => citation.source_id))
  )
  return {
    ...source,
    schema_version: 1,
    people,
    unions,
    parentages,
    sources: source.sources.filter(source => sourceIDs.has(source.id)),
  }
}

// Freeze the released format independently of future changes to the editable schema.
export function legacySchema() {
  return structuredClone(schema)
}
