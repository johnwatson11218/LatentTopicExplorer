select * from documents



CREATE OR REPLACE PROCEDURE run_enqueue_available_work()
LANGUAGE plpgsql
AS $$
BEGIN
    -- Document-level work
    INSERT INTO pipeline_queue (document_id, step)
    SELECT d.id, 'split'
    FROM documents d
    WHERE NOT EXISTS (SELECT 1 FROM pages p WHERE p.document_id = d.id)
    ON CONFLICT (document_id, step) WHERE page_id IS NULL
    DO NOTHING;

    -- Page-level: extract_text
    INSERT INTO pipeline_queue (document_id, page_id, step)
    SELECT p.document_id, p.id, 'extract_text'
    FROM pages p
    WHERE p.extracted_text IS NULL
    ON CONFLICT ( page_id, step) WHERE page_id IS NOT NULL
    DO NOTHING;

    -- Page-level: embed
    INSERT INTO pipeline_queue (document_id, page_id, step)
    SELECT p.document_id, p.id, 'embed'
    FROM pages p
    WHERE p.extracted_text IS NOT NULL
      AND p.embedding IS NULL
    ON CONFLICT ( page_id, step) WHERE page_id IS NOT NULL
    DO NOTHING;
END;
$$;

call run_enqueue_available_work()

select count( * ) from pages 
select pq.step, pq.status, count( * ) from pipeline_queue pq group by pq.step, pq.status


select count(*) from pipeline_queue

CREATE DATABASE second_brain_10_25 TEMPLATE second_brain;


select count( distinct document_id )  from pages 


select * from page_terms_llm
select * from terms;
select term , count( * ) from terms group by term having count( * ) > 1 




	insert into document_terms ( document_id, term_id, page_count, raw_count )  
						 select p.document_id as doc_id, ptl.term_id as term_id, count( ptl.page_id ) as page_count, sum( ptl.count ) as raw_count
						 from page_terms_llm ptl, pages p 
						 where 
						 	p.id = ptl.page_id 
							 group by p.document_id, ptl.term_id



							                         update documents as d set embedding  = ps.embedding from (select document_id as document_id ,   avg( embedding  ) as embedding 
                        from pages p group by p.document_id) as ps( document_id, embedding ) where id = ps.document_id;  




                        alter table pages add column if not exists  page_size int generated always as (length( extracted_text )) stored;
                        
                        alter table documents add column if not exists size int default 0;
                        
                        update documents d set size = sub.x 
                        from ( select p.document_id, sum( length( p.extracted_text ) ) as x from pages p group by p.document_id ) sub
                        where d.id = sub.document_id 

    
    
                            
                            alter table document_categories add column if not exists color varchar;
                            
                                                
            -- need a way to manually remove docs from main collection. 
            -- logical delete, new column, default false etc. 
            
            
            alter table documents add column if not exists logically_deleted bool default false;
            
select * from documents


alter table documents add column if not exists total_terms int default 0; 


	                update documents d set total_terms = sub.x from (
                    select p.document_id as document_id , sum( pt.count  ) as x   from page_terms_llm pt, pages p
                    where p.id = pt.page_id 
                    group by p.document_id ) sub where d.id = sub.document_id ;


					            alter table documents add column if not exists total_pages int default 0;

								update documents d set total_pages = sub.x from ( select p.document_id, count ( p.* ) as x from pages p group by document_id  ) sub where d.id = sub.document_id 

								update document_terms tf set tf = sub.tf 
	from (
		select dt_o.id, dt_o.raw_count::float8  / sub.c::float8 tf   
			from document_terms dt_o, ( 
				select dt.document_id as id, sum( raw_count )  as c 
				from document_terms dt, documents d 
				where d.id = dt.document_id 
				group by dt.document_id 
								 	) sub 
	where sub.id = dt_o.document_id ) sub 
where sub.id = tf.id --> 1 min 51 seconds




----------------------------------------------------------------------------------------------------------------------------------------------------------------------
-------------------- stopping here for now, will attempt mini run
------------------------

/*-- document embeddings
CREATE TABLE doc_embedding AS
SELECT document_id, l2_normalize(avg(embedding)) AS embedding   -- l2_normalize needs pgvector 0.7+
FROM pages GROUP BY document_id;

ALTER TABLE doc_embedding
    ALTER COLUMN embedding TYPE vector(384);

CREATE INDEX ON doc_embedding USING hnsw (embedding vector_cosine_ops);*/



-- document embeddings
CREATE TABLE doc_embedding AS
SELECT document_id, l2_normalize(avg(embedding)) AS embedding   -- l2_normalize needs pgvector 0.7+
FROM pages GROUP BY document_id;

ALTER TABLE doc_embedding ALTER COLUMN embedding TYPE vector(384);

CREATE INDEX ON doc_embedding USING hnsw (embedding vector_cosine_ops);

-- top 5 neighbors per document
CREATE TABLE doc_neighbors AS
SELECT d.document_id, n.document_id AS neighbor_id, n.dist, n.rank
FROM doc_embedding d
CROSS JOIN LATERAL (
    SELECT document_id,
           embedding <=> d.embedding AS dist,
           row_number() OVER (ORDER BY embedding <=> d.embedding) AS rank
    FROM doc_embedding
    WHERE document_id <> d.document_id
    ORDER BY embedding <=> d.embedding
    LIMIT 5
) n;



select dn.document_id, d1.filename, d2.filename, dn.dist
from doc_neighbors dn, documents d1, documents d2
where dn.document_id = d1.id and dn.neighbor_id = d2.id 
order by 1, 4



select count( * ) from pages 



-- top 5 neighbors per document
CREATE TABLE doc_neighbors AS
SELECT d.document_id, n.document_id AS neighbor_id, n.dist, n.rank
FROM doc_embedding d
CROSS JOIN LATERAL (
    SELECT document_id,
           embedding <=> d.embedding AS dist,
           row_number() OVER (ORDER BY embedding <=> d.embedding) AS rank
    FROM doc_embedding
    WHERE document_id <> d.document_id
    ORDER BY embedding <=> d.embedding
    LIMIT 5
) n;



select dn.document_id, d1.filename, d2.filename, dn.dist
from doc_neighbors dn, documents d1, documents d2
where dn.document_id = d1.id and dn.neighbor_id = d2.id 
order by 1, 4



select count( * ) from pages 





SET maintenance_work_mem = '2GB';              -- or more if you have it
SET max_parallel_maintenance_workers = 7;      -- parallel builds need pgvector 0.6+
CREATE INDEX ON pages USING hnsw (embedding vector_cosine_ops);

CREATE TABLE page_neighbors AS
SELECT p.id, n.id AS neighbor_id, n.dist
FROM pages p
CROSS JOIN LATERAL (
    SELECT q.id, q.embedding <=> p.embedding AS dist
    FROM pages q
    WHERE q.document_id <> p.document_id
    ORDER BY q.embedding <=> p.embedding
    LIMIT 5
) n;



select count(*) from page_neighbors



SELECT n_neighbors, count(*) AS pages
FROM (
    SELECT p.id, count(n.neighbor_id) AS n_neighbors
    FROM pages p
    LEFT JOIN page_neighbors n USING (id)
    GROUP BY p.id
) t
GROUP BY n_neighbors
ORDER BY n_neighbors;
------------------------------------------------------------------------------------------------------------------------------------------------------------------------------

WITH category_term_counts AS (
    SELECT
        dc.category_id,
        dt.term_id,
        t.term,
        SUM(dt.raw_count)::float AS term_count
    FROM document_categories dc
    JOIN document_terms dt
        ON dt.document_id = dc.document_id
    JOIN terms t
        ON t.id = dt.term_id
    WHERE dc.category_id >= 0
    GROUP BY dc.category_id, dt.term_id, t.term
),
category_totals AS (
    SELECT
        category_id,
        SUM(term_count) AS total_terms
    FROM category_term_counts
    GROUP BY category_id
),
scored_terms AS (
    SELECT
        ctc.category_id,
        ctc.term,

		/*
        (
            ctc.term_count / NULLIF(ct.total_terms, 0)
        ) * LN(
            (
                (SELECT COUNT(DISTINCT category_id)
                 FROM document_categories
                 WHERE category_id >= 0) + 1.0
            ) /
            (
                COUNT(*) OVER (PARTITION BY ctc.term) + 1.0
            )
        ) */
		
		(1.0 + LN(ctc.term_count)) *
LN(
    (
        (SELECT COUNT(DISTINCT category_id)
         FROM document_categories
         WHERE category_id >= 0) + 1.0
    ) /
    (
        COUNT(*) OVER (PARTITION BY ctc.term) + 1.0
    )
) AS score
    FROM category_term_counts ctc
    JOIN category_totals ct
        ON ct.category_id = ctc.category_id
),
ranked_terms AS (
    SELECT
        category_id,
        term,
        score,
        ROW_NUMBER() OVER (
            PARTITION BY category_id
            ORDER BY score DESC
        ) AS rank
    FROM scored_terms
),
labels( category_id, label ) as ( select category_id , string_agg( term, '-' order by rank )  from ranked_terms where rank <=15 group by category_id ) 
update categories c set label =  labels.label
from labels
where c.id = labels.category_id

--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------

create table pg_page_tokens as select p.id,   to_tsvector( 'english', p.extracted_text )  tokens   from pages p --limit 20000 


select count( * ) from pg_page_tokens;


with ls as ( SELECT p.id AS page_id, u.lexeme AS term, cardinality(u.positions) AS count
FROM pg_page_tokens p
CROSS JOIN LATERAL unnest(p.tokens) AS u(lexeme, positions, weights) )
select * from ls ; -- C == 49_593_880



-- create a new table like terms that is pg_terms and is created using the bulk insert in 1.) below.

-- 1. Ensure all lexemes exist in `terms`
--INSERT INTO terms (term)
create table pg_terms as 
SELECT DISTINCT u.lexeme
FROM pg_page_tokens p
CROSS JOIN LATERAL unnest(p.tokens) AS u(lexeme, positions, weights)

alter table pg_terms add column id integer generated always as identity primary key;
--ON CONFLICT (term) DO NOTHING;

select count( * ) from pg_terms --> 1_566_813
select count( * ) from terms --> 403_155

-- against pg_page_terms, rolling up to pg_document_terms, rolling up to pg_category_terms ( although this exists as CTE )
-- 2. Populate `page_terms` with per-page counts
--INSERT INTO page_terms (page_id, term_id, count)
create table pg_page_terms as 
SELECT
    p.id AS page_id,
    t.id AS term_id,
    cardinality(u.positions) AS count
FROM pg_page_tokens p
CROSS JOIN LATERAL unnest(p.tokens) AS u(lexeme, positions, weights)
JOIN pg_terms t ON t.lexeme = u.lexeme
--ON CONFLICT (page_id, term_id) DO UPDATE SET count = EXCLUDED.count;



select count( * ) from pg_page_terms --> 49_593_880
select count(*  ) from page_terms_llm; --> 20_952_738



---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------

	--insert into document_terms ( document_id, term_id, page_count, raw_count )  

			create table pg_document_terms as
						 select p.document_id as doc_id, ptl.term_id as term_id, count( ptl.page_id ) as page_count, sum( ptl.count ) as raw_count
						 from pg_page_terms ptl, pages p 
						 where 
						 	p.id = ptl.page_id 
							 group by p.document_id, ptl.term_id



WITH category_term_counts AS (
    SELECT
        dc.category_id,
        dt.term_id,
        t.lexeme as term ,
        SUM(dt.raw_count)::float AS term_count
    FROM document_categories dc
    JOIN pg_document_terms dt
        ON dt.doc_id = dc.document_id
    JOIN pg_terms t
        ON t.id = dt.term_id
    WHERE dc.category_id >= 0
    GROUP BY dc.category_id, dt.term_id, t.lexeme
),
category_totals AS (
    SELECT
        category_id,
        SUM(term_count) AS total_terms
    FROM category_term_counts
    GROUP BY category_id
),
scored_terms AS (
    SELECT
        ctc.category_id,
        ctc.term,

		
        (
            ctc.term_count / NULLIF(ct.total_terms, 0)
        ) * LN(
            (
                (SELECT COUNT(DISTINCT category_id)
                 FROM document_categories
                 WHERE category_id >= 0) + 1.0
            ) /
            (
                COUNT(*) OVER (PARTITION BY ctc.term) + 1.0
            )
        ) /*
		
		(1.0 + LN(ctc.term_count)) *
LN(
    (
        (SELECT COUNT(DISTINCT category_id)
         FROM document_categories
         WHERE category_id >= 0) + 1.0
    ) /
    (
        COUNT(*) OVER (PARTITION BY ctc.term) + 1.0
    )
) */ AS score
    FROM category_term_counts ctc
    JOIN category_totals ct
        ON ct.category_id = ctc.category_id
),
ranked_terms AS (
    SELECT
        category_id,
        term,
        score,
        ROW_NUMBER() OVER (
            PARTITION BY category_id
            ORDER BY score DESC
        ) AS rank
    FROM scored_terms
),
labels( category_id, label ) as ( select category_id , string_agg( term, '-' order by rank )  from ranked_terms where rank <=15 group by category_id ) 
update categories c set label =  labels.label
from labels
where c.id = labels.category_id


							 create table categories_snap_1 as select * from categories 





					SELECT ch,  COUNT(*) AS char_count FROM pg_page_tokens,
     				LATERAL unnest(tokens) AS u(lexeme, positions, weights),
     				LATERAL regexp_split_to_table(u.lexeme, '') AS ch
GROUP BY ch order by count(  * ) desc ;
------------------------------------------------------ sql to locate documents that contain cyrill chars ( for example using unicode point range ) --------------------------------------- 
select * from documents d where d.id in ( 
		select  document_id , count( p.id )  from pages p where p.id in (
					SELECT  distinct id
					FROM pg_page_tokens,
					     LATERAL unnest(tokens) AS u(lexeme, positions, weights)
					WHERE u.lexeme ~  '[\u0400-\u04FF]'
			) group by document_id order by count( p.id ) desc  
) 


select * from documents d where d.id in ( select document_id from document_categories dc where dc.category_id = 27 )

select u.lexeme, u.position, p.* from pages p, pg_page_tokens ppt, lateral unnest( tokens ) as u( lexeme, position, weights ) where p.document_id = 88 and p.id = ppt.id 
and u.lexeme ~ '[\u0400-\u04FF]'





'[^[:ascii:]]' -- at least one non ascii char
'[\u0400-\u04FF]' -- cyrillic unicode point range
'^[\u0400-\u04FF]+$'    -- entirely Cyrillic


select * from pages p, pg_page_tokens ppt, lateral unnest( tokens ) as u( lexeme, position, weights )
where p.document_id = 88  and u.lexeme ~ '[^[\u0400-\u04FF]+$]'
and ppt.id = p.id order by p.page_number
